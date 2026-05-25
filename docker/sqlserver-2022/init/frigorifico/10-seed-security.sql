-- 10-seed-security.sql
SET NOCOUNT ON;
USE master;
GO

-- ── Logins ────────────────────────────────────────────────────────────────────
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = 'consultor_readonly')
    CREATE LOGIN consultor_readonly WITH PASSWORD = 'Readonly@2024!';
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = 'analista_qualidade')
    CREATE LOGIN analista_qualidade WITH PASSWORD = 'Qualidade@2024!';
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = 'operador_expedicao')
    CREATE LOGIN operador_expedicao WITH PASSWORD = 'Expedicao@2024!';
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = 'vendedor01')
    CREATE LOGIN vendedor01 WITH PASSWORD = 'Vendedor@2024!';
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = 'vendedor02')
    CREATE LOGIN vendedor02 WITH PASSWORD = 'Vendedor@2024!';
GO

USE FrigorificoABC;
GO
SET NOCOUNT ON;

-- ── Database Users ────────────────────────────────────────────────────────────
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'consultor_readonly')
    CREATE USER consultor_readonly FOR LOGIN consultor_readonly;
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'analista_qualidade')
    CREATE USER analista_qualidade FOR LOGIN analista_qualidade;
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'operador_expedicao')
    CREATE USER operador_expedicao FOR LOGIN operador_expedicao;
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'vendedor01')
    CREATE USER vendedor01 FOR LOGIN vendedor01;
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'vendedor02')
    CREATE USER vendedor02 FOR LOGIN vendedor02;
GO

-- ── Permissões por schema ─────────────────────────────────────────────────────
GRANT SELECT ON SCHEMA::Producao  TO consultor_readonly;
GRANT SELECT ON SCHEMA::Estoque   TO consultor_readonly;
GRANT SELECT ON SCHEMA::Vendas    TO consultor_readonly;
GRANT SELECT ON SCHEMA::Qualidade TO consultor_readonly;

GRANT SELECT, INSERT, UPDATE ON SCHEMA::Qualidade TO analista_qualidade;
GRANT SELECT ON SCHEMA::Producao TO analista_qualidade;

GRANT SELECT, INSERT, UPDATE ON Vendas.Expedicao  TO operador_expedicao;
GRANT SELECT ON Vendas.NotaFiscal                 TO operador_expedicao;
GRANT SELECT ON Estoque.MovimentacaoEstoque        TO operador_expedicao;

GRANT SELECT, INSERT ON Vendas.Pedido TO vendedor01;
GRANT SELECT, INSERT ON Vendas.Pedido TO vendedor02;
DENY DELETE ON Vendas.Pedido TO vendedor01;
DENY DELETE ON Vendas.Pedido TO vendedor02;
GO

-- ── Row-Level Security em Vendas.Pedido ───────────────────────────────────────
IF OBJECT_ID('Vendas.fn_rls_pedido_filter') IS NULL
EXEC('
CREATE FUNCTION Vendas.fn_rls_pedido_filter(@vendedor_login VARCHAR(50))
RETURNS TABLE
WITH SCHEMABINDING
AS RETURN
    SELECT 1 AS result
    WHERE @vendedor_login = USER_NAME()
       OR USER_NAME() IN (''dbo'',''consultor_readonly'',''analista_qualidade'');
');
GO

IF NOT EXISTS (SELECT 1 FROM sys.security_policies WHERE name = 'rls_policy_pedido')
BEGIN
    CREATE SECURITY POLICY Vendas.rls_policy_pedido
    ADD FILTER PREDICATE Vendas.fn_rls_pedido_filter(vendedor_login) ON Vendas.Pedido,
    ADD BLOCK  PREDICATE Vendas.fn_rls_pedido_filter(vendedor_login) ON Vendas.Pedido AFTER INSERT,
    ADD BLOCK  PREDICATE Vendas.fn_rls_pedido_filter(vendedor_login) ON Vendas.Pedido AFTER UPDATE,
    ADD BLOCK  PREDICATE Vendas.fn_rls_pedido_filter(vendedor_login) ON Vendas.Pedido BEFORE UPDATE,
    ADD BLOCK  PREDICATE Vendas.fn_rls_pedido_filter(vendedor_login) ON Vendas.Pedido BEFORE DELETE
    WITH (STATE = ON);
END
GO

-- ── Dynamic Data Masking ──────────────────────────────────────────────────────
-- Verifica se a coluna já está mascarada antes de alterar
IF NOT EXISTS (
    SELECT 1 FROM sys.masked_columns mc
    JOIN sys.tables t ON t.object_id = mc.object_id
    JOIN sys.schemas s ON s.schema_id = t.schema_id
    WHERE s.name = 'Vendas' AND t.name = 'Expedicao' AND mc.name = 'motorista_cpf'
)
ALTER TABLE Vendas.Expedicao
    ALTER COLUMN motorista_cpf ADD MASKED WITH (FUNCTION = 'partial(3,"XXXXX",3)');

IF NOT EXISTS (
    SELECT 1 FROM sys.masked_columns mc
    JOIN sys.tables t ON t.object_id = mc.object_id
    JOIN sys.schemas s ON s.schema_id = t.schema_id
    WHERE s.name = 'Vendas' AND t.name = 'Cliente' AND mc.name = 'cnpj'
)
ALTER TABLE Vendas.Cliente
    ALTER COLUMN cnpj ADD MASKED WITH (FUNCTION = 'partial(2,"XXXXXXXXXX",2)');
GO

GRANT UNMASK ON Vendas.Expedicao(motorista_cpf) TO analista_qualidade;
GRANT UNMASK ON Vendas.Cliente(cnpj) TO analista_qualidade;
GO

-- ── TDE — Transparent Data Encryption ────────────────────────────────────────
USE master;
GO
SET NOCOUNT ON;
IF NOT EXISTS (SELECT 1 FROM sys.symmetric_keys WHERE name = '##MS_DatabaseMasterKey##')
    CREATE MASTER KEY ENCRYPTION BY PASSWORD = 'MasterKey@FrigorificoABC!2024';

IF NOT EXISTS (SELECT 1 FROM sys.certificates WHERE name = 'cert_FrigorificoABC')
BEGIN
    CREATE CERTIFICATE cert_FrigorificoABC
    WITH SUBJECT = 'TDE Certificate FrigorificoABC',
    EXPIRY_DATE = '2030-01-01';

    BACKUP CERTIFICATE cert_FrigorificoABC
    TO FILE = '/var/opt/mssql/cert_FrigorificoABC.cer'
    WITH PRIVATE KEY (
        FILE       = '/var/opt/mssql/cert_FrigorificoABC.pvk',
        ENCRYPTION BY PASSWORD = 'BackupCertKey@FrigorificoABC!2024'
    );
END
GO

USE FrigorificoABC;
GO
SET NOCOUNT ON;
IF NOT EXISTS (SELECT 1 FROM sys.dm_database_encryption_keys WHERE database_id = DB_ID('FrigorificoABC'))
BEGIN
    CREATE DATABASE ENCRYPTION KEY
    WITH ALGORITHM = AES_256
    ENCRYPTION BY SERVER CERTIFICATE cert_FrigorificoABC;

    ALTER DATABASE FrigorificoABC SET ENCRYPTION ON;
    PRINT 'TDE habilitado em FrigorificoABC.';
END
ELSE
    PRINT 'TDE ja configurado.';
GO

-- ── SQL Server Audit em Qualidade.InspecaoSIF ─────────────────────────────────
USE master;
GO
SET NOCOUNT ON;

IF NOT EXISTS (SELECT 1 FROM sys.server_audits WHERE name = 'audit_sif_inspecao')
BEGIN
    CREATE SERVER AUDIT audit_sif_inspecao
    TO FILE (FILEPATH = '/var/opt/mssql/audit/', MAXSIZE = 100 MB, MAX_ROLLOVER_FILES = 5)
    WITH (ON_FAILURE = CONTINUE);

    ALTER SERVER AUDIT audit_sif_inspecao WITH (STATE = ON);
    PRINT 'Server Audit criado e ativado.';
END
GO

USE FrigorificoABC;
GO
SET NOCOUNT ON;
IF NOT EXISTS (SELECT 1 FROM sys.database_audit_specifications WHERE name = 'audspec_sif_inspecao')
BEGIN
    CREATE DATABASE AUDIT SPECIFICATION audspec_sif_inspecao
    FOR SERVER AUDIT audit_sif_inspecao
    ADD (INSERT, UPDATE, DELETE ON Qualidade.InspecaoSIF BY PUBLIC)
    WITH (STATE = ON);
    PRINT 'Database Audit Specification criada.';
END
GO

PRINT '=== SECURITY SETUP CONCLUIDO ===';
PRINT 'Logins: consultor_readonly, analista_qualidade, operador_expedicao, vendedor01, vendedor02';
PRINT 'RLS: Vendas.Pedido - filtro por vendedor_login';
PRINT 'DDM: Expedicao.motorista_cpf, Cliente.cnpj';
PRINT 'TDE: AES_256 habilitado';
PRINT 'Audit: INSERT/UPDATE/DELETE em Qualidade.InspecaoSIF';
GO
