CREATE DATABASE CONSTRUCCION;

USE CONSTRUCCION;


-- 1 TABLA (Clientes y Administradores)
CREATE TABLE usuarios (
    id INT IDENTITY(1,1) PRIMARY KEY,
    nombre VARCHAR(100) NOT NULL,
    correo VARCHAR(100) UNIQUE NOT NULL,
    contrasenia VARCHAR(255) NOT NULL,
    rol VARCHAR(20) DEFAULT 'cliente'
);
GO

-- 2 Tabla de Albañiles 
CREATE TABLE albaniles (
    id INT IDENTITY(1,1) PRIMARY KEY,
    nombre VARCHAR(100) NOT NULL,
    telefono VARCHAR(20) NOT NULL,
    especialidad VARCHAR(150) NOT NULL,
    experiencia_anios INT NOT NULL,
    descripcion_cv TEXT NOT NULL
);
GO

-- 3 Tipos de Cimentación 
CREATE TABLE tipos_cimentacion (
    id INT IDENTITY(1,1) PRIMARY KEY,
    nombre VARCHAR(100) NOT NULL,
    descripcion TEXT NOT NULL,
    ---PRESIO DE M2
    costo_base_m2 DECIMAL(10, 2) NOT NULL
);
GO

-- 4 Tabla de Planos (medidas y costos)
CREATE TABLE planos (
    id INT IDENTITY(1,1) PRIMARY KEY,
    id_usuario INT,
    id_cimentacion INT,
    --- PRA DESCRIPCION DE SU IDEA
    descripcion_cliente TEXT NOT NULL, 
    ---MEDIDAS
    ancho DECIMAL(10, 2) NOT NULL,
    largo DECIMAL(10, 2) NOT NULL,
    profundidad DECIMAL(10, 2) NOT NULL,
    m2 DECIMAL(10, 2) NOT NULL,
    m3 DECIMAL(10, 2) NOT NULL,
    ---PRECIO
    resistencia VARCHAR(50) DEFAULT '280kg/cm2',
    costo_total DECIMAL(12, 2) DEFAULT 0.00,
    fecha_creacion DATETIME DEFAULT GETDATE(),
    CONSTRAINT fk_usuario_plano FOREIGN KEY (id_usuario) 
    REFERENCES usuarios(id) ON DELETE CASCADE,
    CONSTRAINT fk_cimentacion_plano FOREIGN KEY (id_cimentacion) 
    REFERENCES tipos_cimentacion(id) ON DELETE SET NULL
);
GO

-- 5  TABLA MATERIALES CON NOMBRE Y  COSTO 
CREATE TABLE materiales_plano (
    id INT IDENTITY(1,1) PRIMARY KEY,
    id_plano INT,
    nombre_material VARCHAR(100) NOT NULL,
    cantidad DECIMAL(10, 2) NOT NULL,
    unidad_medida VARCHAR(50) NOT NULL,
    precio_unitario DECIMAL(10, 2) NOT NULL,
    subtotal DECIMAL(10, 2) NOT NULL,
    CONSTRAINT fk_plano_material FOREIGN KEY (id_plano) REFERENCES planos(id) ON DELETE CASCADE
);
GO

-- 6 TABLA DE AUDITORIA 
CREATE TABLE auditoria (
    id INT IDENTITY(1,1) PRIMARY KEY,
    tabla VARCHAR(50) NOT NULL,
    accion VARCHAR(10) NOT NULL,
    usuario_sql VARCHAR(128) NOT NULL DEFAULT SUSER_SNAME(),
    fecha DATETIME NOT NULL DEFAULT GETDATE(),
    detalle VARCHAR(500) NULL
);
GO



-- datos de cimulacion

--  Usuarios 
INSERT INTO usuarios (nombre, correo, contrasenia, rol) VALUES
('Dulce Robles', 'dulce.robles@email.com', '123456', 'cliente'),
('José Páez', 'jose.paez@email.com', '123456', 'cliente'),
('Ing. Administrador', 'admin@construccion.com', 'admin123', 'admin');
GO

--  Albañiles 
INSERT INTO albaniles (nombre, telefono, especialidad, experiencia_anios, descripcion_cv) VALUES
('Efraín Díaz', '555-123-4567', 'Especialista en cimentaciones ', 10, 'Maestro albañil con amplia experiencia en obra negra'),
('Genaro Santos', '555-987-6543', 'Estructuras metálicas ', 8, 'Experto en nivelación de terrenos'),
('Pedro Vázquez', '555-456-7890', 'muros y acabados finos', 15, 'Constructor certificado .');
GO

--  Tipos de Cimentación
INSERT INTO tipos_cimentacion (nombre, descripcion, costo_base_m2) VALUES
('Cimentación Corrida de Concreto', 'Ideal forjar muros de carga en suelos firmes, incluye zapatas corridas.', 450.00),
('Losa de Cimentación (Firme Fuerte)', 'Plancha de concreto ideal para terrenos blandos o distribuciones amplias.', 620.00),
('Zapata Islada con murete', 'Recomendada para columnas y puntos de mayor carga estructural.', 380.00);
GO

-- Plano de prueba  (Ej: La casa de 12x9 de Dulce Robles)
INSERT INTO planos (id_usuario, id_cimentacion, descripcion_cliente, ancho, largo, profundidad, m2, m3, resistencia, costo_total) VALUES
(1, 2, 'Quiero una casa de 12m de largo por 9 de ancho, con cimentación fuerte, que incluya baño, recámaras, sala, cocina y una cochera.', 9.00, 12.00, 0.25, 108.00, 27.00, '280kg/cm2', 45300.00);
GO

--- Materiales para ese plano
INSERT INTO materiales_plano (id_plano, nombre_material, cantidad, unidad_medida, precio_unitario, subtotal) VALUES
(1, 'Cemento Gris (50kg)', 120.00, 'Bultos', 220.00, 26400.00),
(1, 'Varilla corrugada 3/8', 45.00, 'Varillas', 180.00, 8100.00),
(1, 'Grava de 3/4', 15.00, 'Metros cúbicos', 450.00, 6750.00),
(1, 'Arena fina', 12.00, 'Metros cúbicos', 337.50, 4050.00);
GO

SELECT * FROM usuarios;

UPDATE planos SET costo_total = 45300.00 WHERE id = 1;