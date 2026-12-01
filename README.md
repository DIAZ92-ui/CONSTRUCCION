const express = require('express');
const cors = require('cors');
const sql = require('mssql');
const jwt = require('jsonwebtoken');

const app = express();
const PORT = process.env.PORT || 5000;
const JWT_SECRET = process.env.JWT_SECRET || 'clave_secreta_construccion_2026';

app.use(cors());
app.use(express.json());

const dbConfig = {
  user: process.env.DB_USER || 'sa',
  password: process.env.DB_PASSWORD || '123456',
  server: process.env.DB_SERVER || 'localhost',
  port: Number(process.env.DB_PORT || 1433),
  database: process.env.DB_NAME || 'CONSTRUCCION',
  options: {
    encrypt: false,
    trustServerCertificate: true
  }
};

// Reutiliza una única instancia de conexión (pool) para evitar abrir/cerrar en cada petición
let poolPromise;
function getPool() {
  if (!poolPromise) {
    poolPromise = sql.connect(dbConfig)
      .then(pool => {
        console.log('Conectado a CONSTRUCCION');
        return pool;
      })
      .catch(err => {
        poolPromise = null;
        console.error('Error al conectar a SQL Server:', err);
        throw err;
      });
  }
  return poolPromise;
}

// Uso: auth() exige estar logueado; auth(['admin']) exige además tener rol 'admin'
function auth(rolesPermitidos = []) {
  return (req, res, next) => {
    const header = req.headers.authorization || '';
    const token = header.startsWith('Bearer ') ? header.slice(7) : null;
    if (!token) return res.status(401).json({ error: 'Token no proporcionado' });

    try {
      const payload = jwt.verify(token, JWT_SECRET);
      req.usuario = payload;
      if (rolesPermitidos.length && !rolesPermitidos.includes(payload.rol)) {
        return res.status(403).json({ error: 'Acceso denegado' });
      }
      next();
    } catch {
      return res.status(401).json({ error: 'Token inválido o expirado' });
    }
  };
}

// --- LOGIN Y REGISTRO ---
app.post('/login', async (req, res) => {
  const { correo, contrasenia } = req.body || {};
  if (!correo || !contrasenia) {
    return res.status(400).json({ error: 'Correo y contraseña requeridos' });
  }
  try {
    const pool = await getPool();
    const result = await pool.request()
      .input('correo', sql.VarChar(100), correo.trim())
      .input('contrasenia', sql.VarChar(255), contrasenia)
      .query(`
        SELECT id, nombre, correo, rol
        FROM dbo.usuarios
        WHERE correo = @correo
          AND (
            contrasenia = @contrasenia
            OR contrasenia = CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', @contrasenia), 2)
          )
      `);

    const usuario = result.recordset[0];
    if (!usuario) {
      return res.status(401).json({ error: 'Credenciales incorrectas' });
    }

    const token = jwt.sign(
      { id: usuario.id, nombre: usuario.nombre, correo: usuario.correo, rol: usuario.rol },
      JWT_SECRET,
      { expiresIn: '8h' }
    );
    res.json({ token, usuario });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.post('/registro', async (req, res) => {
  const { nombre, correo, contrasenia } = req.body || {};
  if (!nombre || !correo || !contrasenia) {
    return res.status(400).json({ error: 'Todos los campos son obligatorios' });
  }
  try {
    const pool = await getPool();
    const existe = await pool.request()
      .input('correo', sql.VarChar(100), correo.trim())
      .query('SELECT id FROM dbo.usuarios WHERE correo = @correo');

    if (existe.recordset.length) {
      return res.status(400).json({ error: 'Ya existe un usuario con ese correo' });
    }

    const ins = await pool.request()
      .input('nombre', sql.VarChar(100), nombre.trim())
      .input('correo', sql.VarChar(100), correo.trim())
      .input('contrasenia', sql.VarChar(255), contrasenia)
      .query(`
        INSERT INTO dbo.usuarios (nombre, correo, contrasenia, rol)
        VALUES (@nombre, @correo, @contrasenia, 'cliente');

        SELECT CAST(SCOPE_IDENTITY() AS INT) AS id;
      `);

    const usuario = {
      id: ins.recordset[0]?.id ?? null,
      nombre: nombre.trim(),
      correo: correo.trim(),
      rol: 'cliente'
    };

    const token = jwt.sign(
      { id: usuario.id, nombre: usuario.nombre, correo: usuario.correo, rol: usuario.rol },
      JWT_SECRET,
      { expiresIn: '8h' }
    );
    res.status(201).json({ token, usuario });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// --- CRUD: ALBAÑILES ---
app.get('/albaniles', auth(), async (req, res) => {
  try {
    const pool = await getPool();
    const r = await pool.request().query('SELECT * FROM dbo.albaniles ORDER BY id ASC');
    res.json(r.recordset);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.post('/albaniles', auth(['admin']), async (req, res) => {
  const { nombre, telefono, especialidad, experiencia_anios, descripcion_cv } = req.body;
  try {
    const pool = await getPool();
    const r = await pool.request()
      .input('nombre', sql.VarChar(100), nombre)
      .input('telefono', sql.VarChar(20), telefono)
      .input('especialidad', sql.VarChar(150), especialidad)
      .input('experiencia_anios', sql.Int, Number(experiencia_anios || 0))
      .input('descripcion_cv', sql.Text, descripcion_cv || '')
      .query(`
        INSERT INTO dbo.albaniles (nombre, telefono, especialidad, experiencia_anios, descripcion_cv)
        VALUES (@nombre, @telefono, @especialidad, @experiencia_anios, @descripcion_cv);

        SELECT CAST(SCOPE_IDENTITY() AS INT) AS id;
      `);
    res.status(201).json({
      id: r.recordset[0]?.id ?? null,
      nombre,
      telefono,
      especialidad,
      experiencia_anios: Number(experiencia_anios || 0),
      descripcion_cv: descripcion_cv || ''
    });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.put('/albaniles/:id', auth(['admin']), async (req, res) => {
  const { nombre, telefono, especialidad, experiencia_anios, descripcion_cv } = req.body;
  try {
    const pool = await getPool();
    await pool.request()
      .input('id', sql.Int, Number(req.params.id))
      .input('nombre', sql.VarChar(100), nombre)
      .input('telefono', sql.VarChar(20), telefono)
      .input('especialidad', sql.VarChar(150), especialidad)
      .input('experiencia_anios', sql.Int, Number(experiencia_anios || 0))
      .input('descripcion_cv', sql.Text, descripcion_cv || '')
      .query(`
        UPDATE dbo.albaniles
        SET nombre = @nombre, telefono = @telefono, especialidad = @especialidad,
            experiencia_anios = @experiencia_anios, descripcion_cv = @descripcion_cv
        WHERE id = @id
      `);
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.delete('/albaniles/:id', auth(['admin']), async (req, res) => {
  try {
    const pool = await getPool();
    await pool.request().input('id', sql.Int, Number(req.params.id))
      .query('DELETE FROM dbo.albaniles WHERE id = @id');
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// --- CRUD: TIPOS DE CIMENTACIÓN ---
app.get('/tipos_cimentacion', auth(), async (req, res) => {
  try {
    const pool = await getPool();
    const r = await pool.request().query('SELECT * FROM dbo.tipos_cimentacion ORDER BY id ASC');
    res.json(r.recordset);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.post('/tipos_cimentacion', auth(['admin']), async (req, res) => {
  const { nombre, descripcion, costo_base_m2 } = req.body;
  try {
    const pool = await getPool();
    const r = await pool.request()
      .input('nombre', sql.VarChar(100), nombre)
      .input('descripcion', sql.Text, descripcion || '')
      .input('costo_base_m2', sql.Decimal(10, 2), Number(costo_base_m2 || 0))
      .query(`
        INSERT INTO dbo.tipos_cimentacion (nombre, descripcion, costo_base_m2)
        VALUES (@nombre, @descripcion, @costo_base_m2);

        SELECT CAST(SCOPE_IDENTITY() AS INT) AS id;
      `);
    res.status(201).json({
      id: r.recordset[0]?.id ?? null,
      nombre,
      descripcion: descripcion || '',
      costo_base_m2: Number(costo_base_m2 || 0)
    });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.put('/tipos_cimentacion/:id', auth(['admin']), async (req, res) => {
  const { nombre, descripcion, costo_base_m2 } = req.body;
  try {
    const pool = await getPool();
    await pool.request()
      .input('id', sql.Int, Number(req.params.id))
      .input('nombre', sql.VarChar(100), nombre)
      .input('descripcion', sql.Text, descripcion || '')
      .input('costo_base_m2', sql.Decimal(10, 2), Number(costo_base_m2 || 0))
      .query(`
        UPDATE dbo.tipos_cimentacion
        SET nombre = @nombre, descripcion = @descripcion, costo_base_m2 = @costo_base_m2
        WHERE id = @id
      `);
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.delete('/tipos_cimentacion/:id', auth(['admin']), async (req, res) => {
  try {
    const pool = await getPool();
    await pool.request().input('id', sql.Int, Number(req.params.id))
      .query('DELETE FROM dbo.tipos_cimentacion WHERE id = @id');
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// --- CRUD: PLANOS ---
app.get('/planos', auth(), async (req, res) => {
  try {
    const pool = await getPool();
    const request = pool.request();
    let whereClause = '';

    if (req.usuario.rol !== 'admin') {
      whereClause = 'WHERE p.id_usuario = @id_usuario';
      request.input('id_usuario', sql.Int, Number(req.usuario.id));
    }

    const r = await request.query(`
      SELECT
        p.*,
        u.nombre AS usuario,
        t.nombre AS cimentacion,
        a.nombre AS albanil
      FROM dbo.planos p
      LEFT JOIN dbo.usuarios u ON u.id = p.id_usuario
      LEFT JOIN dbo.tipos_cimentacion t ON t.id = p.id_cimentacion
      LEFT JOIN dbo.albaniles a ON a.id = p.id_albanil
      ${whereClause}
      ORDER BY p.id DESC
    `);
    res.json(r.recordset);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.post('/planos', auth(), async (req, res) => {
  const {
    id_usuario,
    id_albanil,
    id_cimentacion,
    descripcion_cliente,
    ancho,
    largo,
    profundidad = 0.25,
    resistencia = '280kg/cm2'
  } = req.body || {};

  if (!id_cimentacion) {
    return res.status(400).json({ error: 'El campo "id_cimentacion" es obligatorio' });
  }
  if (!descripcion_cliente || !ancho || !largo) {
    return res.status(400).json({ error: 'Descripción, ancho y largo son obligatorios' });
  }

  const anchoNum = Number(ancho);
  const largoNum = Number(largo);
  const profNum = Number(profundidad || 0.25);
  if (anchoNum <= 0 || largoNum <= 0 || profNum <= 0) {
    return res.status(400).json({ error: 'Las medidas deben ser mayores a cero' });
  }

  const usuarioFinal = req.usuario.rol === 'admin' && id_usuario ? Number(id_usuario) : Number(req.usuario.id);
  const albanilFinal = id_albanil ? Number(id_albanil) : null;
  const cimentacionFinal = Number(id_cimentacion);

  try {
    const pool = await getPool();
    const cimRes = await pool.request()
      .input('id_cim', sql.Int, cimentacionFinal)
      .query('SELECT costo_base_m2 FROM dbo.tipos_cimentacion WHERE id = @id_cim');

    if (!cimRes.recordset.length) {
      return res.status(400).json({ error: 'El tipo de cimentación no existe' });
    }

    const tarifa = Number(cimRes.recordset[0].costo_base_m2 || 500);
    const m2 = Number((anchoNum * largoNum).toFixed(2));
    const m3 = Number((anchoNum * largoNum * profNum).toFixed(2));
    const costoTotal = Number((m2 * tarifa).toFixed(2));

    const ins = await pool.request()
      .input('id_usuario', sql.Int, usuarioFinal)
      .input('id_albanil', sql.Int, albanilFinal)
      .input('id_cimentacion', sql.Int, cimentacionFinal)
      .input('descripcion_cliente', sql.VarChar(sql.MAX), descripcion_cliente.trim())
      .input('ancho', sql.Decimal(10, 2), anchoNum)
      .input('largo', sql.Decimal(10, 2), largoNum)
      .input('profundidad', sql.Decimal(10, 2), profNum)
      .input('m2', sql.Decimal(10, 2), m2)
      .input('m3', sql.Decimal(10, 2), m3)
      .input('resistencia', sql.VarChar(50), resistencia)
      .input('costo_total', sql.Decimal(12, 2), costoTotal)
      .query(`
        INSERT INTO dbo.planos (
          id_usuario, id_albanil, id_cimentacion, descripcion_cliente,
          ancho, largo, profundidad, m2, m3, resistencia, costo_total
        )
        VALUES (
          @id_usuario, @id_albanil, @id_cimentacion, @descripcion_cliente,
          @ancho, @largo, @profundidad, @m2, @m3, @resistencia, @costo_total
        );

        SELECT CAST(SCOPE_IDENTITY() AS INT) AS id;
      `);

    res.status(201).json({
      id: ins.recordset[0]?.id ?? null,
      id_usuario: usuarioFinal,
      id_albanil: albanilFinal,
      id_cimentacion: cimentacionFinal,
      descripcion_cliente: descripcion_cliente.trim(),
      ancho: anchoNum,
      largo: largoNum,
      profundidad: profNum,
      m2,
      m3,
      resistencia,
      costo_total: costoTotal
    });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.put('/planos/:id', auth(['admin']), async (req, res) => {
  const idPlano = Number(req.params.id);
  const {
    id_usuario,
    id_albanil,
    id_cimentacion,
    descripcion_cliente,
    ancho,
    largo,
    profundidad = 0.25,
    resistencia = '280kg/cm2',
    costo_total
  } = req.body || {};

  try {
    const pool = await getPool();
    const actualRes = await pool.request()
      .input('id', sql.Int, idPlano)
      .query('SELECT * FROM dbo.planos WHERE id = @id');

    if (!actualRes.recordset.length) {
      return res.status(404).json({ error: 'Plano no encontrado' });
    }

    const prev = actualRes.recordset[0];
    const anchoNum = ancho !== undefined && ancho !== '' ? Number(ancho) : Number(prev.ancho);
    const largoNum = largo !== undefined && largo !== '' ? Number(largo) : Number(prev.largo);
    const profNum = profundidad !== undefined && profundidad !== '' ? Number(profundidad) : Number(prev.profundidad || 0.25);
    const m2 = Number((anchoNum * largoNum).toFixed(2));
    const m3 = Number((anchoNum * largoNum * profNum).toFixed(2));

    let costoFinal = costo_total !== undefined && costo_total !== '' ? Number(costo_total) : Number(prev.costo_total || 0);
    if ((costo_total === undefined || costo_total === '') && (ancho !== undefined || largo !== undefined || id_cimentacion !== undefined)) {
      const cimId = id_cimentacion !== undefined && id_cimentacion !== '' ? Number(id_cimentacion) : Number(prev.id_cimentacion);
      if (cimId) {
        const cimRes = await pool.request().input('id_cim', sql.Int, cimId)
          .query('SELECT costo_base_m2 FROM dbo.tipos_cimentacion WHERE id = @id_cim');
        if (cimRes.recordset.length) {
          costoFinal = Number((m2 * Number(cimRes.recordset[0].costo_base_m2 || 0)).toFixed(2));
        }
      }
    }

    const albanilFinal =
      id_albanil === undefined
        ? (prev.id_albanil ?? null)
        : (id_albanil === '' || id_albanil === null ? null : Number(id_albanil));

    const cimentacionFinal =
      id_cimentacion === undefined
        ? (prev.id_cimentacion ?? null)
        : (id_cimentacion === '' || id_cimentacion === null ? null : Number(id_cimentacion));

    await pool.request()
      .input('id', sql.Int, idPlano)
      .input('id_usuario', sql.Int, id_usuario !== undefined && id_usuario !== '' ? Number(id_usuario) : Number(prev.id_usuario))
      .input('id_albanil', sql.Int, albanilFinal)
      .input('id_cimentacion', sql.Int, cimentacionFinal)
      .input('descripcion_cliente', sql.VarChar(sql.MAX), descripcion_cliente ?? prev.descripcion_cliente)
      .input('ancho', sql.Decimal(10, 2), anchoNum)
      .input('largo', sql.Decimal(10, 2), largoNum)
      .input('profundidad', sql.Decimal(10, 2), profNum)
      .input('m2', sql.Decimal(10, 2), m2)
      .input('m3', sql.Decimal(10, 2), m3)
      .input('resistencia', sql.VarChar(50), resistencia || prev.resistencia)
      .input('costo_total', sql.Decimal(12, 2), costoFinal)
      .query(`
        UPDATE dbo.planos
        SET
          id_usuario = @id_usuario,
          id_albanil = @id_albanil,
          id_cimentacion = @id_cimentacion,
          descripcion_cliente = @descripcion_cliente,
          ancho = @ancho,
          largo = @largo,
          profundidad = @profundidad,
          m2 = @m2,
          m3 = @m3,
          resistencia = @resistencia,
          costo_total = @costo_total
        WHERE id = @id
      `);
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.delete('/planos/:id', auth(['admin']), async (req, res) => {
  try {
    const pool = await getPool();
    await pool.request().input('id', sql.Int, Number(req.params.id))
      .query('DELETE FROM dbo.planos WHERE id = @id');
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// --- CRUD: MATERIALES POR PLANO ---
app.get('/materiales_plano', auth(), async (req, res) => {
  try {
    const pool = await getPool();
    const r = await pool.request().query('SELECT * FROM dbo.materiales_plano ORDER BY id DESC');
    res.json(r.recordset);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.post('/materiales_plano', auth(['admin']), async (req, res) => {
  const { id_plano, nombre_material, cantidad, unidad_medida, precio_unitario } = req.body;
  const cant = Number(cantidad || 0);
  const prec = Number(precio_unitario || 0);
  const sub = Number((cant * prec).toFixed(2));
  try {
    const pool = await getPool();
    const r = await pool.request()
      .input('id_plano', sql.Int, Number(id_plano))
      .input('nombre_material', sql.VarChar(100), nombre_material)
      .input('cantidad', sql.Decimal(10, 2), cant)
      .input('unidad_medida', sql.VarChar(50), unidad_medida)
      .input('precio_unitario', sql.Decimal(10, 2), prec)
      .input('subtotal', sql.Decimal(10, 2), sub)
      .query(`
        INSERT INTO dbo.materiales_plano (id_plano, nombre_material, cantidad, unidad_medida, precio_unitario, subtotal)
        VALUES (@id_plano, @nombre_material, @cantidad, @unidad_medida, @precio_unitario, @subtotal);

        SELECT CAST(SCOPE_IDENTITY() AS INT) AS id;
      `);
    res.status(201).json({
      id: r.recordset[0]?.id ?? null,
      id_plano: Number(id_plano),
      nombre_material,
      cantidad: cant,
      unidad_medida,
      precio_unitario: prec,
      subtotal: sub
    });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.put('/materiales_plano/:id', auth(['admin']), async (req, res) => {
  const { id_plano, nombre_material, cantidad, unidad_medida, precio_unitario } = req.body;
  const cant = Number(cantidad || 0);
  const prec = Number(precio_unitario || 0);
  const sub = Number((cant * prec).toFixed(2));
  try {
    const pool = await getPool();
    await pool.request()
      .input('id', sql.Int, Number(req.params.id))
      .input('id_plano', sql.Int, Number(id_plano))
      .input('nombre_material', sql.VarChar(100), nombre_material)
      .input('cantidad', sql.Decimal(10, 2), cant)
      .input('unidad_medida', sql.VarChar(50), unidad_medida)
      .input('precio_unitario', sql.Decimal(10, 2), prec)
      .input('subtotal', sql.Decimal(10, 2), sub)
      .query(`
        UPDATE dbo.materiales_plano
        SET id_plano = @id_plano,
            nombre_material = @nombre_material,
            cantidad = @cantidad,
            unidad_medida = @unidad_medida,
            precio_unitario = @precio_unitario,
            subtotal = @subtotal
        WHERE id = @id
      `);
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.delete('/materiales_plano/:id', auth(['admin']), async (req, res) => {
  try {
    const pool = await getPool();
    await pool.request().input('id', sql.Int, Number(req.params.id))
      .query('DELETE FROM dbo.materiales_plano WHERE id = @id');
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// --- CRUD: USUARIOS ---
app.get('/usuarios', auth(['admin']), async (req, res) => {
  try {
    const pool = await getPool();
    const r = await pool.request().query('SELECT id, nombre, correo, rol FROM dbo.usuarios ORDER BY id ASC');
    res.json(r.recordset);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.post('/usuarios', auth(['admin']), async (req, res) => {
  const { nombre, correo, contrasenia, rol } = req.body || {};
  if (!nombre || !correo || !contrasenia) {
    return res.status(400).json({ error: 'Nombre, correo y contraseña requeridos' });
  }
  try {
    const pool = await getPool();
    const existe = await pool.request()
      .input('correo', sql.VarChar(100), correo.trim())
      .query('SELECT id FROM dbo.usuarios WHERE correo = @correo');
    if (existe.recordset.length) {
      return res.status(400).json({ error: 'Ya existe un usuario con ese correo' });
    }

    const r = await pool.request()
      .input('nombre', sql.VarChar(100), nombre.trim())
      .input('correo', sql.VarChar(100), correo.trim())
      .input('contrasenia', sql.VarChar(255), contrasenia)
      .input('rol', sql.VarChar(20), rol || 'cliente')
      .query(`
        INSERT INTO dbo.usuarios (nombre, correo, contrasenia, rol)
        VALUES (@nombre, @correo, @contrasenia, @rol);

        SELECT CAST(SCOPE_IDENTITY() AS INT) AS id;
      `);
    res.status(201).json({
      id: r.recordset[0]?.id ?? null,
      nombre: nombre.trim(),
      correo: correo.trim(),
      rol: rol || 'cliente'
    });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.put('/usuarios/:id', auth(['admin']), async (req, res) => {
  const { nombre, correo, contrasenia, rol } = req.body || {};
  try {
    const pool = await getPool();
    const request = pool.request()
      .input('id', sql.Int, Number(req.params.id))
      .input('nombre', sql.VarChar(100), nombre.trim())
      .input('correo', sql.VarChar(100), correo.trim())
      .input('rol', sql.VarChar(20), rol || 'cliente');

    if (contrasenia && contrasenia.trim() !== '') {
      request.input('contrasenia', sql.VarChar(255), contrasenia);
      await request.query(`
        UPDATE dbo.usuarios
        SET nombre = @nombre, correo = @correo, contrasenia = @contrasenia, rol = @rol
        WHERE id = @id
      `);
    } else {
      await request.query(`
        UPDATE dbo.usuarios
        SET nombre = @nombre, correo = @correo, rol = @rol
        WHERE id = @id
      `);
    }
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.delete('/usuarios/:id', auth(['admin']), async (req, res) => {
  try {
    const pool = await getPool();
    await pool.request().input('id', sql.Int, Number(req.params.id))
      .query('DELETE FROM dbo.usuarios WHERE id = @id');
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// --- AUDITORÍA Y REPORTES DE USUARIOS ---
app.get('/auditoria', auth(['admin']), async (req, res) => {
  try {
    const pool = await getPool();
    // Ejecuta la consulta: los registros más recientes
    const r = await pool.request().query('SELECT TOP 100 * FROM dbo.auditoria ORDER BY id DESC');
    // Envía las filas al cliente en formato JSON
    res.json(r.recordset);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.get('/reportes/clientes', auth(['admin']), async (req, res) => {
  try {
    const pool = await getPool();
    const r = await pool.request().query(`
      SELECT
        u.id,
        u.nombre AS cliente,
        u.correo,
        COUNT(p.id) AS total_pedidos,
        ISNULL(SUM(p.m2), 0) AS total_m2,
        ISNULL(SUM(p.costo_total), 0) AS inversion_total
      FROM dbo.usuarios u
      LEFT JOIN dbo.planos p ON p.id_usuario = u.id
      WHERE u.rol = 'cliente'
      GROUP BY u.id, u.nombre, u.correo
      ORDER BY total_pedidos DESC, inversion_total DESC
    `);
    res.json(r.recordset);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.listen(PORT, () => {
  console.log(`API en http://localhost:${PORT}`);
  getPool().catch(() => {});
});
