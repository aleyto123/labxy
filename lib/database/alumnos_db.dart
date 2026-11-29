import 'package:sqflite/sqflite.dart';

class AlumnosDb {
  AlumnosDb._(this._db);

  final Database _db;

  static Future<AlumnosDb> abrir({
    required List<Map<String, Object?>> alumnosIniciales,
    String ruta = 'gestion_alumnos.db',
    DatabaseFactory? factory,
  }) async {
    final db = await (factory ?? databaseFactory).openDatabase(
      ruta,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute('''
            CREATE TABLE alumnos (
              id TEXT NOT NULL PRIMARY KEY,
              nombre TEXT NOT NULL CHECK (length(trim(nombre)) > 0),
              apellido TEXT NOT NULL CHECK (length(trim(apellido)) > 0),
              nota REAL NOT NULL CHECK (nota >= 0 AND nota <= 20)
            )
          ''');
          final lote = db.batch();
          for (final alumno in alumnosIniciales) {
            lote.insert('alumnos', alumno);
          }
          await lote.commit(noResult: true);
        },
      ),
    );
    return AlumnosDb._(db);
  }

  Future<List<Map<String, Object?>>> listar() =>
      _db.query('alumnos', orderBy: 'rowid ASC');

  Future<void> insertar(Map<String, Object?> alumno) async {
    await _db.insert('alumnos', alumno);
  }

  Future<void> actualizar(Map<String, Object?> alumno) async {
    final campos = Map.of(alumno)..remove('id');
    final filas = await _db.update(
      'alumnos',
      campos,
      where: 'id = ?',
      whereArgs: [alumno['id']],
    );
    if (filas != 1) throw StateError('El alumno ya no existe');
  }

  Future<void> eliminar(String id) async {
    await _db.delete('alumnos', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> cerrar() => _db.close();
}
