import 'dart:convert';
import 'dart:io';
// Mantiene compatibilidad con el SDK del laboratorio original.
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart'
    show DefaultMaterialLocalizations, Drawer, Scaffold;
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart' show DatabaseFactory;

import 'package:shared_preferences/shared_preferences.dart';

import 'database/alumnos_db.dart';
import 'api/alumnos_api.dart';

const morado = Color(0xFF6046B5);
const tinta = Color(0xFF211B38);
const fondo = Color(0xFFF5F4FA);
const lavanda = Color(0xFFEEEAFB);
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
    iniciarConMensaje('Abre esta aplicación en un dispositivo Android o iOS.');
    return;
  }

  try {
    final estado = await Datos.abrir(await SharedPreferences.getInstance());
    runApp(MyApp(estado: estado));
  } catch (error, stack) {
    FlutterError.reportError(
      FlutterErrorDetails(exception: error, stack: stack),
    );
    iniciarConMensaje(
      'No se pudo conectar con la API. Inicia el servidor y vuelve a abrir la aplicación.',
    );
  }
}

void iniciarConMensaje(String mensaje) => runApp(
  CupertinoApp(
    home: CupertinoPageScaffold(
      child: SafeArea(child: Center(child: Text(mensaje))),
    ),
  ),
);

class Datos extends ChangeNotifier {
  Datos._(this.prefs, this._db, this.alumnos, this.api) {
    final perfilGuardado = prefs.getString('perfil');
    perfil = perfilGuardado == null
        ? {
            'nombre': 'Rony Bellido Chambi',
            'email': 'rony@gmail.com',
            'telefono': '912345678',
            'rol': 'Docente',
            'avatar': '',
          }
        : Map<String, dynamic>.from(jsonDecode(perfilGuardado) as Map);
  }

  final SharedPreferences prefs;
  final AlumnosDb _db;
  final AlumnosApi api;
  bool sesion = false;
  List<Map<String, dynamic>> alumnos;
  late Map<String, dynamic> perfil;

  static Future<Datos> abrir(
    SharedPreferences prefs, {
    DatabaseFactory? factory,
    AlumnosApi? api,
    String ruta = 'gestion_alumnos.db',
  }) async {
    final listaGuardada = prefs.getString('alumnos');
    final iniciales = listaGuardada == null
        ? <Map<String, Object?>>[
            {'id': '1', 'nombre': 'Ana', 'apellido': 'Torres', 'nota': 18.0},
            {'id': '2', 'nombre': 'Luis', 'apellido': 'García', 'nota': 12.0},
            {'id': '3', 'nombre': 'María', 'apellido': 'López', 'nota': 9.0},
            {'id': '4', 'nombre': 'Carlos', 'apellido': 'Ruiz', 'nota': 15.0},
          ]
        : (jsonDecode(listaGuardada) as List)
              .map((a) => Map<String, Object?>.from(a as Map))
              .toList();
    final db = await AlumnosDb.abrir(
      alumnosIniciales: iniciales,
      factory: factory,
      ruta: ruta,
    );
    try {
      final estado = Datos._(prefs, db, [], api ?? AlumnosApi());
      await estado._recargarAlumnos();
      return estado;
    } catch (_) {
      await db.cerrar();
      rethrow;
    }
  }

  Future<void> guardarAlumno(
    Map<String, dynamic> alumno, {
    required bool editar,
  }) async {
    if (editar) {
      await api.actualizar(alumno);
    } else {
      await api.insertar(alumno);
    }
    await _recargarAlumnos();
  }

  Future<void> eliminar(String id) async {
    await api.eliminar(id);
    await _recargarAlumnos();
  }

  Future<void> _recargarAlumnos() async {
    alumnos = await api.listar();
    notifyListeners();
  }

  Future<void> cerrar() => _db.cerrar();

  Future<void> guardarPerfil(Map<String, dynamic> nuevoPerfil) async {
    if (!await prefs.setString('perfil', jsonEncode(nuevoPerfil))) {
      throw Exception('No se pudo guardar el perfil');
    }
    perfil = nuevoPerfil;
    notifyListeners();
  }
}

Future<void> aviso(BuildContext context, String mensaje) =>
    showCupertinoDialog<void>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('Gestión de alumnos'),
        content: Text(mensaje),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context),
            child: const Text('Aceptar'),
          ),
        ],
      ),
    );

String? obligatorio(String? valor) =>
    valor == null || valor.trim().isEmpty ? 'Campo obligatorio' : null;
bool correoValido(String valor) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(valor.trim());
String notaTexto(num nota) => nota == nota.roundToDouble()
    ? nota.toInt().toString().padLeft(2, '0')
    : nota.toString();
String? validarNota(String? valor) {
  // EXTRA: admite coma o punto, rechaza valores no finitos y limita la nota.
  final numero = double.tryParse((valor ?? '').trim().replaceAll(',', '.'));
  return numero == null || !numero.isFinite || numero < 0 || numero > 20
      ? 'Ingresa una nota entre 0 y 20'
      : null;
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, required this.estado});

  final Datos estado;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider.value(
    value: estado,
    child: CupertinoApp(
      title: 'Gestión de alumnos',
      localizationsDelegates: const [DefaultMaterialLocalizations.delegate],
      debugShowCheckedModeBanner: false,
      theme: const CupertinoThemeData(
        brightness: Brightness.light,
        primaryColor: morado,
        scaffoldBackgroundColor: fondo,
        barBackgroundColor: fondo,
      ),
      // Conserva las rutas y el control de sesión de las semanas 7 y 8.
      onGenerateRoute: (settings) {
        Widget pantalla;
        if (settings.name == '/' || !estado.sesion) {
          pantalla = const LoginPage();
        } else {
          switch (settings.name) {
            case '/alumnos':
              pantalla = const AlumnosPage();
              break;
            case '/registro':
              pantalla = RegistroPage(
                alumno: settings.arguments as Map<String, dynamic>?,
              );
              break;
            case '/perfil':
              pantalla = const PerfilPage();
              break;
            default:
              pantalla = const MenuPage();
          }
        }
        return CupertinoPageRoute<void>(
          settings: settings,
          builder: (_) => pantalla,
        );
      },
    ),
  );
}

// Cupertino no tiene Card: una superficie redondeada cumple la misma función.
class Tarjeta extends StatelessWidget {
  const Tarjeta({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: CupertinoColors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: const Color(0xFFECEAF2)),
    ),
    child: child,
  );
}

class Pagina extends StatelessWidget {
  const Pagina({
    super.key,
    required this.titulo,
    required this.child,
    this.accion,
  });
  final String titulo;
  final Widget child;
  final Widget? accion;
  @override
  Widget build(BuildContext context) => CupertinoPageScaffold(
    navigationBar: CupertinoNavigationBar(
      middle: Text(titulo),
      trailing: accion,
      previousPageTitle: 'Atrás',
    ),
    child: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: child,
        ),
      ),
    ),
  );
}

class Campo extends StatelessWidget {
  const Campo({
    super.key,
    required this.etiqueta,
    required this.controlador,
    this.validator = obligatorio,
    this.teclado,
    this.oculto = false,
    this.suffix,
  });
  final String etiqueta;
  final TextEditingController controlador;
  final String? Function(String?)? validator;
  final TextInputType? teclado;
  final bool oculto;
  final Widget? suffix;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 8, bottom: 6),
          child: Text(
            etiqueta,
            style: const TextStyle(
              fontSize: 13,
              color: tinta,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Tarjeta(
          child: Row(
            children: [
              Expanded(
                child: CupertinoTextFormFieldRow(
                  controller: controlador,
                  placeholder: etiqueta,
                  validator: validator,
                  keyboardType: teclado,
                  obscureText: oculto,

                  autocorrect: !oculto && teclado != TextInputType.emailAddress,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                ),
              ),
              if (suffix != null) suffix!,
              const SizedBox(width: 8),
            ],
          ),
        ),
      ],
    ),
  );
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final formulario = GlobalKey<FormState>();
  final email = TextEditingController();
  final password = TextEditingController();
  bool ocultar = true;
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  void ingresar() {
    if (!formulario.currentState!.validate()) return;
    if (email.text.trim().toLowerCase() == 'rony@gmail.com' &&
        password.text == '123') {
      context.read<Datos>().sesion = true;
      Navigator.pushNamedAndRemoveUntil(context, '/menu', (_) => false);
    } else {
      aviso(context, 'Correo o contraseña incorrectos.');
    }
  }

  @override
  Widget build(BuildContext context) => Pagina(
    titulo: 'Sección A',
    child: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: tinta,
            borderRadius: BorderRadius.circular(26),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF584493),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Icon(
                  CupertinoIcons.book_fill,
                  color: CupertinoColors.white,
                  size: 25,
                ),
              ),
              const SizedBox(height: 28),
              const Text(
                'MI AULA',
                style: TextStyle(
                  color: Color(0xFFC7B8F1),
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Iniciar Sesión',
                style: TextStyle(
                  fontSize: 29,
                  fontWeight: FontWeight.bold,
                  color: CupertinoColors.white,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Gestiona tus alumnos y sus notas desde un solo lugar.',
                style: TextStyle(
                  color: Color(0xFFD8D1E8),
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 26),
        const Text(
          'Bienvenido',
          style: TextStyle(
            color: tinta,
            fontSize: 21,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Ingresa tus datos para continuar.',
          style: TextStyle(color: Color(0xFF777188), fontSize: 14),
        ),
        const SizedBox(height: 22),
        Form(
          key: formulario,
          child: Column(
            children: [
              Campo(
                etiqueta: 'Email',
                controlador: email,
                teclado: TextInputType.emailAddress,
                validator: (v) =>
                    correoValido(v ?? '') ? null : 'Email no válido',
              ),
              Campo(
                etiqueta: 'Contraseña',
                controlador: password,
                oculto: ocultar,
                suffix: CupertinoButton(
                  padding: EdgeInsets.zero,
                  onPressed: () => setState(() => ocultar = !ocultar),
                  child: Icon(
                    ocultar ? CupertinoIcons.eye : CupertinoIcons.eye_slash,
                    semanticLabel: 'Mostrar u ocultar contraseña',
                  ),
                ),
              ),
              SizedBox(
                width: double.infinity,
                child: CupertinoButton.filled(
                  onPressed: ingresar,
                  child: const Text('LOGIN'),
                ),
              ),
              CupertinoButton(
                onPressed: () => aviso(
                  context,
                  'Acceso de demostración local: rony@gmail.com / 123. No se envían correos de recuperación.',
                ),
                child: const Text('¿Olvidaste tu contraseña?'),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class MenuPage extends StatelessWidget {
  const MenuPage({super.key});
  Future<void> salir(BuildContext context) async {
    final confirmar = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('Cerrar sesión'),
        content: const Text('¿Deseas cerrar tu sesión?'),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Salir'),
          ),
        ],
      ),
    );
    if (confirmar == true && context.mounted) {
      context.read<Datos>().sesion = false;
      Navigator.pushNamedAndRemoveUntil(context, '/', (_) => false);
    }
  }

  @override
  Widget build(BuildContext context) => Pagina(
    titulo: 'Menú',
    child: Consumer<Datos>(
      builder: (context, datos, _) {
        final alumnos = datos.alumnos;
        final aprobados = alumnos.where((a) => (a['nota'] as num) >= 11).length;
        final promedio = alumnos.isEmpty
            ? '—'
            : (alumnos.fold<double>(0, (suma, a) => suma + (a['nota'] as num)) /
                      alumnos.length)
                  .toStringAsFixed(1);
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: tinta,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: const Icon(
                      CupertinoIcons.book_fill,
                      color: CupertinoColors.white,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'MI AULA',
                          style: TextStyle(
                            color: morado,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.4,
                          ),
                        ),
                        SizedBox(height: 3),
                        Text(
                          'Panel del docente',
                          style: TextStyle(
                            color: tinta,
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    onPressed: () => Navigator.pushNamed(context, '/perfil'),
                    child: const Icon(
                      CupertinoIcons.person_crop_circle,
                      size: 30,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: const Color(0xFF211B38),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'RESUMEN DE ALUMNOS',
                      style: TextStyle(
                        color: Color(0xFFCEC5ED),
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Tu aula, en orden.',
                      style: TextStyle(
                        color: CupertinoColors.white,
                        fontSize: 25,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Consulta tus registros y notas.',
                      style: TextStyle(color: Color(0xFFD6D0E5), fontSize: 14),
                    ),
                    const SizedBox(height: 25),
                    Row(
                      children: [
                        Expanded(
                          child: _Indicador(
                            valor: alumnos.length.toString(),
                            etiqueta: 'Alumnos',
                          ),
                        ),
                        Expanded(
                          child: _Indicador(
                            valor: aprobados.toString(),
                            etiqueta: 'Aprobados',
                          ),
                        ),
                        Expanded(
                          child: _Indicador(
                            valor: promedio,
                            etiqueta: 'Promedio',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 26),
              const Text(
                'Alumnos',
                style: TextStyle(
                  color: tinta,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 5),
              const Text(
                'Accede a tus registros',
                style: TextStyle(color: Color(0xFF777188), fontSize: 13),
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final tarjetas = [
                    _AccionPrincipal(
                      titulo: 'Registrar Alumnos',
                      detalle: 'Añadir un registro',
                      icono: CupertinoIcons.person_badge_plus,
                      color: const Color(0xFF6046B5),
                      onTap: () => Navigator.pushNamed(context, '/registro'),
                    ),
                    _AccionPrincipal(
                      titulo: 'Listar Alumnos',
                      detalle: 'Consultar y editar',
                      icono: CupertinoIcons.list_bullet,
                      color: const Color(0xFF157E7D),
                      onTap: () => Navigator.pushNamed(context, '/alumnos'),
                    ),
                  ];
                  if (constraints.maxWidth < 300) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        tarjetas[0],
                        const SizedBox(height: 12),
                        tarjetas[1],
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: tarjetas[0]),
                      const SizedBox(width: 12),
                      Expanded(child: tarjetas[1]),
                    ],
                  );
                },
              ),
              const SizedBox(height: 26),
              const Text(
                'Cuenta',
                style: TextStyle(
                  color: tinta,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Tarjeta(
                child: Column(
                  children: [
                    CupertinoListTile(
                      leading: const Icon(
                        CupertinoIcons.person_crop_circle,
                        color: morado,
                      ),
                      title: const Text(
                        'Perfil',
                        style: TextStyle(
                          color: tinta,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      trailing: const CupertinoListTileChevron(),
                      onTap: () => Navigator.pushNamed(context, '/perfil'),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: Color(0xFFECEAF2)),
                        child: SizedBox(height: 1, width: double.infinity),
                      ),
                    ),
                    CupertinoListTile(
                      leading: const Icon(
                        CupertinoIcons.square_arrow_right,
                        color: CupertinoColors.systemRed,
                      ),
                      title: const Text(
                        'Logout',
                        style: TextStyle(
                          color: tinta,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      trailing: const CupertinoListTileChevron(),
                      onTap: () => salir(context),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

class _Indicador extends StatelessWidget {
  const _Indicador({required this.valor, required this.etiqueta});
  final String valor;
  final String etiqueta;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        valor,
        style: const TextStyle(
          color: CupertinoColors.white,
          fontSize: 24,
          fontWeight: FontWeight.bold,
        ),
      ),
      const SizedBox(height: 3),
      Text(
        etiqueta,
        style: const TextStyle(color: Color(0xFFC9C2DB), fontSize: 12),
      ),
    ],
  );
}

class _AccionPrincipal extends StatelessWidget {
  const _AccionPrincipal({
    required this.titulo,
    required this.detalle,
    required this.icono,
    required this.color,
    required this.onTap,
  });

  final String titulo;
  final String detalle;
  final IconData icono;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => CupertinoButton(
    padding: EdgeInsets.zero,
    onPressed: onTap,
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: CupertinoColors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE9E6F1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icono, color: color, size: 23),
          ),
          const SizedBox(height: 18),
          Text(
            titulo,
            style: const TextStyle(
              color: tinta,
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            detalle,
            style: const TextStyle(color: Color(0xFF777188), fontSize: 12),
          ),
          const SizedBox(height: 14),
          Icon(CupertinoIcons.arrow_right, color: color, size: 18),
        ],
      ),
    ),
  );
}

class AlumnosPage extends StatefulWidget {
  const AlumnosPage({super.key});
  @override
  State<AlumnosPage> createState() => _AlumnosPageState();
}

class _AlumnosPageState extends State<AlumnosPage> {
  String busqueda = '';
  Future<void> opciones(Map<String, dynamic> alumno) async {
    final accion = await showCupertinoModalPopup<String>(
      context: context,
      builder: (context) => CupertinoActionSheet(
        title: Text('${alumno['nombre']} ${alumno['apellido']}'),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(context, 'editar'),
            child: const Text('Editar'),
          ),
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(context, 'eliminar'),
            child: const Text('Eliminar'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
      ),
    );
    if (!mounted) return;
    if (accion == 'editar') {
      Navigator.pushNamed(context, '/registro', arguments: alumno);
    }
    if (accion == 'eliminar') {
      await confirmarEliminacion(alumno);
    }
  }

  Future<void> confirmarEliminacion(Map<String, dynamic> alumno) async {
    final confirmar = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('Eliminar alumno'),
        content: Text('¿Eliminar a ${alumno['nombre']} ${alumno['apellido']}?'),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;
    try {
      await context.read<Datos>().eliminar(alumno['id'] as String);
    } catch (_) {
      if (mounted) aviso(context, 'No se pudo eliminar. Intenta nuevamente.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: Drawer(
      child: SafeArea(
        child: ListView(
          children: [
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'Gestión de alumnos',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
            ),
            CupertinoListTile(
              leading: const Icon(CupertinoIcons.list_bullet),
              title: const Text('Listar Alumnos'),
              onTap: () => Navigator.pop(context),
            ),
            CupertinoListTile(
              leading: const Icon(CupertinoIcons.person_add),
              title: const Text('Registrar Alumnos'),
              onTap: () => navegarDesdeMenu('/registro'),
            ),
            CupertinoListTile(
              leading: const Icon(CupertinoIcons.person_crop_circle),
              title: const Text('Perfil'),
              onTap: () => navegarDesdeMenu('/perfil'),
            ),
          ],
        ),
      ),
    ),
    body: Builder(
      builder: (context) => CupertinoPageScaffold(
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            CupertinoSliverNavigationBar(
              largeTitle: const Text('Alumnos'),
              previousPageTitle: 'Menú',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CupertinoButton(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    onPressed: () => Scaffold.of(context).openDrawer(),
                    child: const Icon(
                      CupertinoIcons.bars,
                      semanticLabel: 'Abrir menú lateral',
                    ),
                  ),
                  CupertinoButton(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    onPressed: () => Navigator.pushNamed(context, '/registro'),
                    child: const Icon(
                      CupertinoIcons.add,
                      semanticLabel: 'Registrar alumno',
                    ),
                  ),
                ],
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CupertinoSearchTextField(
                      placeholder: 'Buscar alumno...',
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: CupertinoColors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE8E5F0)),
                      ),
                      onChanged: (v) => setState(() => busqueda = v),
                    ),
                    const SizedBox(height: 24),
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: tinta,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              color: const Color(0xFF493B70),
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: const Icon(
                              CupertinoIcons.person_2_fill,
                              color: CupertinoColors.white,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 14),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Tu directorio',
                                  style: TextStyle(
                                    color: CupertinoColors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'Consulta y administra tus alumnos',
                                  style: TextStyle(
                                    color: Color(0xFFD0C9DF),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    Consumer<Datos>(
                      builder: (context, datos, _) => Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Directorio',
                            style: TextStyle(
                              color: tinta,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '${datos.alumnos.length} registrados',
                            style: const TextStyle(
                              color: Color(0xFF777188),
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Consumer<Datos>(
              builder: (context, datos, _) {
                final visibles = datos.alumnos
                    .where(
                      (a) => '${a['nombre']} ${a['apellido']}'
                          .toLowerCase()
                          .contains(busqueda.trim().toLowerCase()),
                    )
                    .toList();
                if (visibles.isEmpty) {
                  return SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: lavanda,
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: const Icon(
                              CupertinoIcons.person_2,
                              color: morado,
                              size: 36,
                            ),
                          ),
                          const SizedBox(height: 18),
                          Text(
                            datos.alumnos.isEmpty
                                ? 'No hay alumnos registrados'
                                : 'No se encontraron alumnos',
                            style: const TextStyle(
                              color: tinta,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (datos.alumnos.isEmpty) ...[
                            const SizedBox(height: 8),
                            const Text(
                              'Agrega un alumno para comenzar',
                              style: TextStyle(
                                color: CupertinoColors.secondaryLabel,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                }
                return SliverSafeArea(
                  top: false,
                  minimum: const EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverList.builder(
                    itemCount: visibles.length,
                    itemBuilder: (context, index) {
                      final alumno = visibles[index];
                      final nota = alumno['nota'] as num;
                      final aprobado = nota >= 11;
                      final color = aprobado
                          ? CupertinoColors.systemGreen
                          : CupertinoColors.systemRed;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Dismissible(
                          key: ValueKey(alumno['id']),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 20),
                            decoration: BoxDecoration(
                              color: CupertinoColors.systemRed,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: const Icon(
                              CupertinoIcons.trash,
                              color: CupertinoColors.white,
                            ),
                          ),
                          confirmDismiss: (_) async {
                            await confirmarEliminacion(alumno);
                            return false;
                          },
                          child: Tarjeta(
                            child: CupertinoListTile(
                              padding: const EdgeInsets.all(16),
                              leadingSize: 44,
                              leading: Container(
                                width: 44,
                                height: 44,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: lavanda,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: const Icon(
                                  CupertinoIcons.person_fill,
                                  size: 20,
                                  color: morado,
                                ),
                              ),
                              title: Text(
                                '${alumno['nombre']} ${alumno['apellido']}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  'Nota: ${notaTexto(nota)} · ${aprobado ? 'Aprobado' : 'Desaprobado'}',
                                  style: TextStyle(color: color),
                                ),
                              ),
                              trailing: CupertinoButton(
                                padding: EdgeInsets.zero,
                                onPressed: () => opciones(alumno),
                                child: Icon(
                                  CupertinoIcons.ellipsis,
                                  semanticLabel:
                                      'Opciones de ${alumno['nombre']}',
                                ),
                              ),
                              onTap: () => opciones(alumno),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ],
        ),
      ),
    ),
  );

  void navegarDesdeMenu(String ruta) {
    final navegador = Navigator.of(context);
    navegador.pop();
    navegador.pushNamed(ruta);
  }
}

class RegistroPage extends StatefulWidget {
  const RegistroPage({super.key, this.alumno});
  final Map<String, dynamic>? alumno;
  @override
  State<RegistroPage> createState() => _RegistroPageState();
}

class _RegistroPageState extends State<RegistroPage> {
  final formulario = GlobalKey<FormState>();
  late final nombre = TextEditingController(
    text: widget.alumno?['nombre'] as String?,
  );
  late final apellido = TextEditingController(
    text: widget.alumno?['apellido'] as String?,
  );
  late final nota = TextEditingController(
    text: widget.alumno?['nota']?.toString(),
  );
  bool guardando = false;
  @override
  void dispose() {
    nombre.dispose();
    apellido.dispose();
    nota.dispose();
    super.dispose();
  }

  Future<void> guardar() async {
    if (guardando || !formulario.currentState!.validate()) return;
    setState(() => guardando = true);
    try {
      await context.read<Datos>().guardarAlumno({
        'id':
            widget.alumno?['id'] ??
            DateTime.now().microsecondsSinceEpoch.toString(),
        'nombre': nombre.text.trim(),
        'apellido': apellido.text.trim(),
        'nota': double.parse(nota.text.trim().replaceAll(',', '.')),
      }, editar: widget.alumno != null);
      if (!mounted) return;
      Navigator.popUntil(context, ModalRoute.withName('/menu'));
      Navigator.pushNamed(context, '/alumnos');
    } catch (_) {
      if (mounted) {
        setState(() => guardando = false);
        aviso(context, 'No se pudo guardar. Intenta nuevamente.');
      }
    }
  }

  @override
  Widget build(BuildContext context) => Pagina(
    titulo: widget.alumno == null ? 'Registrar Alumno' : 'Editar Alumno',
    child: Form(
      key: formulario,
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: tinta,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF594895),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    CupertinoIcons.person_add,
                    size: 26,
                    color: CupertinoColors.white,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.alumno == null
                            ? 'Nuevo alumno'
                            : 'Actualizar alumno',
                        style: const TextStyle(
                          color: CupertinoColors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Completa sus datos y su nota',
                        style: TextStyle(
                          color: Color(0xFFD7CFE7),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Datos del alumno',
            style: TextStyle(
              color: tinta,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Completa los campos para guardar el registro.',
            style: TextStyle(color: Color(0xFF777188), fontSize: 13),
          ),
          const SizedBox(height: 20),
          Campo(etiqueta: 'Nombre del alumno', controlador: nombre),
          Campo(etiqueta: 'Apellido', controlador: apellido),
          Campo(
            etiqueta: 'Nota (0 - 20)',
            controlador: nota,
            teclado: const TextInputType.numberWithOptions(decimal: true),
            validator: validarNota,
          ),
          const Text(
            'La nota mínima aprobatoria es 11.',
            style: TextStyle(
              color: CupertinoColors.secondaryLabel,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 24),
          CupertinoButton.filled(
            onPressed: guardando ? null : guardar,
            child: Text(
              guardando
                  ? 'GUARDANDO...'
                  : widget.alumno == null
                  ? 'GUARDAR'
                  : 'GUARDAR CAMBIOS',
            ),
          ),
        ],
      ),
    ),
  );
}

class PerfilPage extends StatefulWidget {
  const PerfilPage({super.key});
  @override
  State<PerfilPage> createState() => _PerfilPageState();
}

class _PerfilPageState extends State<PerfilPage> {
  bool cambiandoAvatar = false;
  Future<void> cambiarAvatar() async {
    if (cambiandoAvatar) return;
    setState(() => cambiandoAvatar = true);
    try {
      final imagen = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 300,
        maxHeight: 300,
        imageQuality: 70,
      );
      if (imagen != null) {
        final bytes = await imagen.readAsBytes();
        if (bytes.length > 500000) {
          if (mounted) {
            await aviso(context, 'Elige una imagen menor de 500 KB.');
          }
          return;
        }
        if (!mounted) return;
        // EXTRA: base64 conserva el avatar junto con los datos locales del perfil.
        final datos = context.read<Datos>();
        await datos.guardarPerfil({
          ...datos.perfil,
          'avatar': base64Encode(bytes),
        });
      }
    } catch (_) {
      if (mounted) await aviso(context, 'No se pudo guardar la imagen.');
    } finally {
      if (mounted) setState(() => cambiandoAvatar = false);
    }
  }

  @override
  Widget build(BuildContext context) => Pagina(
    titulo: 'Perfil',
    child: Consumer<Datos>(
      builder: (context, datos, _) {
        final perfil = datos.perfil;
        final avatar = perfil['avatar'] as String;
        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: tinta,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                children: [
                  ClipOval(
                    child: Container(
                      width: 96,
                      height: 96,
                      color: const Color(0xFFE8E0FA),
                      child: avatar.isEmpty
                          ? const Icon(
                              CupertinoIcons.person_fill,
                              size: 52,
                              color: morado,
                            )
                          : Image.memory(
                              base64Decode(avatar),
                              fit: BoxFit.cover,
                            ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    perfil['nombre'] as String,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: CupertinoColors.white,
                      fontSize: 23,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    perfil['rol'] as String,
                    style: const TextStyle(
                      color: Color(0xFFCCC3E6),
                      fontSize: 14,
                    ),
                  ),
                  CupertinoButton(
                    onPressed: cambiandoAvatar ? null : cambiarAvatar,
                    child: const Text(
                      'Cambiar foto',
                      style: TextStyle(color: Color(0xFFD2C2FF)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Información personal',
              style: TextStyle(
                color: tinta,
                fontSize: 19,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Tarjeta(
              child: Column(
                children: [
                  for (final campo in [
                    ['Nombre', 'nombre', CupertinoIcons.person],
                    ['Email', 'email', CupertinoIcons.mail],
                    ['Teléfono', 'telefono', CupertinoIcons.phone],
                    ['Rol', 'rol', CupertinoIcons.person_crop_rectangle],
                  ])
                    CupertinoListTile(
                      padding: const EdgeInsets.all(16),
                      leading: Icon(campo[2] as IconData, color: morado),
                      title: Text(campo[0] as String),
                      subtitle: Text(perfil[campo[1]] as String),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            CupertinoButton.filled(
              onPressed: () => Navigator.push<void>(
                context,
                CupertinoPageRoute(builder: (_) => const EditarPerfilPage()),
              ),
              child: const Text('EDITAR PERFIL'),
            ),
          ],
        );
      },
    ),
  );
}

class EditarPerfilPage extends StatefulWidget {
  const EditarPerfilPage({super.key});
  @override
  State<EditarPerfilPage> createState() => _EditarPerfilPageState();
}

class _EditarPerfilPageState extends State<EditarPerfilPage> {
  final formulario = GlobalKey<FormState>();
  late final nombre = TextEditingController(
    text: context.read<Datos>().perfil['nombre'] as String,
  );
  late final telefono = TextEditingController(
    text: context.read<Datos>().perfil['telefono'] as String,
  );
  bool guardando = false;
  @override
  void dispose() {
    nombre.dispose();
    telefono.dispose();
    super.dispose();
  }

  Future<void> guardar() async {
    if (guardando || !formulario.currentState!.validate()) return;
    setState(() => guardando = true);
    try {
      final datos = context.read<Datos>();
      await datos.guardarPerfil({
        ...datos.perfil,
        'nombre': nombre.text.trim(),
        'telefono': telefono.text.trim(),
      });
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() => guardando = false);
        aviso(context, 'No se pudo guardar el perfil.');
      }
    }
  }

  @override
  Widget build(BuildContext context) => Pagina(
    titulo: 'Editar perfil',
    child: Form(
      key: formulario,
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: tinta,
              borderRadius: BorderRadius.circular(22),
            ),
            child: const Row(
              children: [
                Icon(
                  CupertinoIcons.person_crop_circle_badge_checkmark,
                  color: CupertinoColors.white,
                  size: 32,
                ),
                SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Datos de tu cuenta',
                        style: TextStyle(
                          color: CupertinoColors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 5),
                      Text(
                        'Actualiza tu información personal.',
                        style: TextStyle(
                          color: Color(0xFFD7CFE7),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Información personal',
            style: TextStyle(
              color: tinta,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          Campo(etiqueta: 'Nombre', controlador: nombre),
          Campo(
            etiqueta: 'Teléfono',
            controlador: telefono,
            teclado: TextInputType.phone,
            validator: (v) => RegExp(r'^\d{9}$').hasMatch((v ?? '').trim())
                ? null
                : 'Ingresa un teléfono de 9 dígitos',
          ),
          CupertinoButton.filled(
            onPressed: guardando ? null : guardar,
            child: Text(guardando ? 'GUARDANDO...' : 'GUARDAR CAMBIOS'),
          ),
        ],
      ),
    ),
  );
}
