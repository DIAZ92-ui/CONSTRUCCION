

-- 1. Logins (a nivel servidor, se crean en master)
USE master;
GO

IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = 'lg_cliente')
    CREATE LOGIN lg_cliente   WITH PASSWORD = 'ADMIN', CHECK_POLICY = OFF;
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = 'lg_consulta')
    CREATE LOGIN lg_consulta  WITH PASSWORD = 'ADMIN', CHECK_POLICY = OFF;
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = 'lg_admin_app')
    CREATE LOGIN lg_admin_app WITH PASSWORD = 'ADMIN', CHECK_POLICY = OFF;
GO

USE CONSTRUCCION;
GO

-- 2. Usuarios de la base de datos, ligados a cada login
IF DATABASE_PRINCIPAL_ID('us_cliente') IS NULL
    CREATE USER us_cliente   FOR LOGIN lg_cliente;
IF DATABASE_PRINCIPAL_ID('us_consulta') IS NULL
    CREATE USER us_consulta  FOR LOGIN lg_consulta;
IF DATABASE_PRINCIPAL_ID('us_admin_app') IS NULL
    CREATE USER us_admin_app FOR LOGIN lg_admin_app;
GO

-- 3. Roles
IF DATABASE_PRINCIPAL_ID('rol_cliente') IS NULL   CREATE ROLE rol_cliente;
IF DATABASE_PRINCIPAL_ID('rol_consulta') IS NULL  CREATE ROLE rol_consulta;
IF DATABASE_PRINCIPAL_ID('rol_admin_app') IS NULL CREATE ROLE rol_admin_app;
GO

-- 4. Asignar cada usuario a su rol
ALTER ROLE rol_cliente   ADD MEMBER us_cliente;
ALTER ROLE rol_consulta  ADD MEMBER us_consulta;
ALTER ROLE rol_admin_app ADD MEMBER us_admin_app;
GO

-- 5. Permisos del rol CLIENTE

GRANT EXECUTE ON dbo.sp_registrar_usuario        TO rol_cliente;
GRANT EXECUTE ON dbo.sp_consultar_planos_usuario TO rol_cliente;
GRANT EXECUTE ON dbo.sp_detalle_plano            TO rol_cliente;
GRANT EXECUTE ON dbo.sp_crear_plano_completo     TO rol_cliente;
GRANT EXECUTE ON dbo.sp_agregar_material         TO rol_cliente;
GRANT SELECT  ON dbo.tipos_cimentacion           TO rol_cliente;   -- catálogo
GRANT SELECT  ON dbo.albaniles                   TO rol_cliente;   -- catálogo
DENY  SELECT, INSERT, UPDATE, DELETE ON dbo.usuarios TO rol_cliente;
DENY  DELETE ON dbo.planos                       TO rol_cliente;
GO

-- 6. Permisos del rol CONSULTA 
GRANT SELECT ON SCHEMA::dbo TO rol_consulta;
DENY  SELECT ON dbo.usuarios(contrasenia) TO rol_consulta;         -- no ve contraseñas
DENY  INSERT, UPDATE, DELETE ON SCHEMA::dbo TO rol_consulta;
GO

-- 7. Permisos del rol ADMIN DE LA APLICACION
--    Puede leer, escribir y ejecutar, pero NO crear/modificar/borrar tablas.
GRANT SELECT, INSERT, UPDATE, DELETE, EXECUTE ON SCHEMA::dbo TO rol_admin_app;
DENY  ALTER ON SCHEMA::dbo TO rol_admin_app;
GO

-- Verificación: usuarios y a qué rol pertenece cada uno
SELECT r.name AS rol, m.name AS usuario
FROM sys.database_role_members rm
JOIN sys.database_principals r ON r.principal_id = rm.role_principal_id
JOIN sys.database_principals m ON m.principal_id = rm.member_principal_id
WHERE r.name IN ('rol_cliente', 'rol_consulta', 'rol_admin_app');
GO


/* 
   PRUEBAS DE PERMISOS
    */

-- Prueba 1: CLIENTE puede ejecutar procedimientos, NO leer tablas directamente
EXECUTE AS USER = 'us_cliente';
    PRINT 'Usuario actual: ' + USER_NAME();
    EXEC sp_consultar_planos_usuario @id_usuario = 1;       -- permitido
    BEGIN TRY
        SELECT * FROM dbo.usuarios;                          -- denegado
    END TRY
    BEGIN CATCH
        PRINT 'Cliente sin acceso a usuarios: ' + ERROR_MESSAGE();
    END CATCH
REVERT;
GO

-- Prueba 2: CONSULTA puede leer, NO modificar ni ver contraseñas
EXECUTE AS USER = 'us_consulta';
    PRINT 'Usuario actual: ' + USER_NAME();
    SELECT id, nombre, correo, rol FROM dbo.usuarios;        
    -- permitido (sin contraseña)
    BEGIN TRY
        SELECT contrasenia FROM dbo.usuarios;               
        -- denegado
    END TRY
    BEGIN CATCH
        PRINT 'Consulta no ve contraseñas: ' + ERROR_MESSAGE();
    END CATCH
    BEGIN TRY
        DELETE FROM dbo.planos;                              
        -- denegado
    END TRY
    BEGIN CATCH
        PRINT 'Consulta no puede borrar: ' + ERROR_MESSAGE();
    END CATCH
REVERT;
GO

-- Prueba 3: ADMIN DE LA APLICACION puede modificar datos, NO la estructura
EXECUTE AS USER = 'us_admin_app';
    PRINT 'Usuario actual: ' + USER_NAME();
    UPDATE dbo.albaniles SET experiencia_anios = experiencia_anios WHERE id = 1;   
    -- permitido
    BEGIN TRY
        CREATE TABLE dbo.prueba_no_permitida (id INT);      
        -- denegado
    END TRY
    BEGIN CATCH
        PRINT 'Admin de app no puede crear tablas: ' + ERROR_MESSAGE();
    END CATCH
REVERT;
GO

PRINT 'Seguridad configurada y probada correctamente.';
GO