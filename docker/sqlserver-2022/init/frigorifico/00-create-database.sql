-- 00-create-database.sql
-- Idempotente: não recria se já existir.
USE master;
GO
IF NOT EXISTS (SELECT 1 FROM sys.databases WHERE name = 'FrigorificoABC')
BEGIN
    CREATE DATABASE FrigorificoABC
        COLLATE Latin1_General_CI_AS;
    ALTER DATABASE FrigorificoABC SET RECOVERY FULL;
    PRINT 'FrigorificoABC criado.';
END
ELSE
    PRINT 'FrigorificoABC já existe — pulando criação.';
GO
USE FrigorificoABC;
GO
