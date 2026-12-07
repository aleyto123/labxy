const http = require('node:http');
const { DatabaseSync } = require('node:sqlite');
const path = require('node:path');
const db = new DatabaseSync(process.env.DB_PATH || path.join(__dirname, 'alumnos.sqlite'));
db.exec('CREATE TABLE IF NOT EXISTS alumnos (id TEXT PRIMARY KEY, nombre TEXT NOT NULL, apellido TEXT NOT NULL, nota REAL NOT NULL CHECK(nota BETWEEN 0 AND 20))');

function responder(res, status, body) {
  res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8' });
  res.end(JSON.stringify(body));
}

http.createServer(async (req, res) => {
  try {
    const pathname = new URL(req.url, 'http://localhost').pathname;
    const match = /^\/alumnos\/([^/]+)$/.exec(pathname);
    const id = match ? decodeURIComponent(match[1]) : null;
    if (req.method === 'GET' && pathname === '/alumnos') {
      return responder(res, 200, db.prepare('SELECT * FROM alumnos ORDER BY rowid').all());
    }
    if ((req.method === 'POST' && pathname === '/alumnos') || (req.method === 'PUT' && id)) {
      let texto = '';
      for await (const parte of req) {
        texto += parte;
        if (texto.length > 16384) return responder(res, 413, { error: 'Contenido demasiado grande' });
      }
      const alumno = JSON.parse(texto);
      if (typeof alumno.id !== 'string' || !alumno.id.trim() ||
          typeof alumno.nombre !== 'string' || !alumno.nombre.trim() ||
          typeof alumno.apellido !== 'string' || !alumno.apellido.trim() ||
          typeof alumno.nota !== 'number' || !Number.isFinite(alumno.nota) ||
          alumno.nota < 0 || alumno.nota > 20 || (id && alumno.id !== id)) {
        return responder(res, 400, { error: 'Datos de alumno inválidos' });
      }
      if (req.method === 'POST') {
        if (db.prepare('SELECT id FROM alumnos WHERE id = ?').get(alumno.id)) {
          return responder(res, 409, { error: 'El alumno ya existe' });
        }
        db.prepare('INSERT INTO alumnos VALUES (?, ?, ?, ?)').run(alumno.id, alumno.nombre.trim(), alumno.apellido.trim(), alumno.nota);
        return responder(res, 201, alumno);
      }
      const resultado = db.prepare('UPDATE alumnos SET nombre = ?, apellido = ?, nota = ? WHERE id = ?').run(alumno.nombre.trim(), alumno.apellido.trim(), alumno.nota, id);
      return resultado.changes ? responder(res, 200, alumno) : responder(res, 404, { error: 'Alumno no encontrado' });
    }
    if (req.method === 'DELETE' && id) {
      const resultado = db.prepare('DELETE FROM alumnos WHERE id = ?').run(id);
      return resultado.changes ? responder(res, 200, { mensaje: 'Alumno eliminado' }) : responder(res, 404, { error: 'Alumno no encontrado' });
    }
    responder(res, 404, { error: 'Ruta no encontrada' });
  } catch (error) {
    if (error instanceof SyntaxError || error instanceof URIError) return responder(res, 400, { error: 'Solicitud inválida' });
    console.error(error);
    responder(res, 500, { error: 'Error interno' });
  }
}).listen(Number(process.env.PORT || 3000), '0.0.0.0', () => console.log('API iniciada en puerto ' + (process.env.PORT || 3000)));
