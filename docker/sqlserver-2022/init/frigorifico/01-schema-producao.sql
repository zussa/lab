-- 01-schema-producao.sql
USE FrigorificoABC;
GO
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'Producao')
    EXEC('CREATE SCHEMA Producao');
GO

IF OBJECT_ID('Producao.TurnoProducao') IS NULL
CREATE TABLE Producao.TurnoProducao (
    id           INT          IDENTITY(1,1) NOT NULL,
    data_turno   DATE         NOT NULL,
    turno        TINYINT      NOT NULL,  -- 1=manhã, 2=tarde, 3=noite
    supervisor   VARCHAR(100) NOT NULL,
    capacidade   SMALLINT     NOT NULL DEFAULT 300,
    CONSTRAINT PK_TurnoProducao PRIMARY KEY CLUSTERED (id),
    CONSTRAINT UQ_TurnoProducao UNIQUE (data_turno, turno),
    CONSTRAINT CK_TurnoProducao_turno CHECK (turno IN (1,2,3))
);
GO

IF OBJECT_ID('Producao.LinhaProducao') IS NULL
CREATE TABLE Producao.LinhaProducao (
    id     TINYINT      IDENTITY(1,1) NOT NULL,
    nome   VARCHAR(60)  NOT NULL,
    tipo   VARCHAR(10)  NOT NULL,  -- bovino, suino, aves
    status TINYINT      NOT NULL DEFAULT 1,  -- 1=ativa, 0=inativa
    CONSTRAINT PK_LinhaProducao PRIMARY KEY CLUSTERED (id),
    CONSTRAINT CK_LinhaProducao_tipo CHECK (tipo IN ('bovino','suino','aves'))
);
GO

IF OBJECT_ID('Producao.OrdemAbate') IS NULL
CREATE TABLE Producao.OrdemAbate (
    id              INT          IDENTITY(1,1) NOT NULL,
    data_abate      DATE         NOT NULL,
    linha_id        TINYINT      NOT NULL,
    turno_id        INT          NOT NULL,
    qtd_prevista    SMALLINT     NOT NULL,
    qtd_realizada   SMALLINT     NOT NULL DEFAULT 0,
    status          TINYINT      NOT NULL DEFAULT 1,  -- 1=aberta, 2=concluída, 3=cancelada
    CONSTRAINT PK_OrdemAbate PRIMARY KEY CLUSTERED (id),
    CONSTRAINT FK_OrdemAbate_Linha  FOREIGN KEY (linha_id)  REFERENCES Producao.LinhaProducao(id),
    CONSTRAINT FK_OrdemAbate_Turno  FOREIGN KEY (turno_id)  REFERENCES Producao.TurnoProducao(id)
);
GO
-- PLANTADO: FILLFACTOR=100 (padrão do SQL Server, mas problemático em tabela write-heavy)
-- Em tabelas com muitos INSERTs intercalados, fill factor 100 não deixa espaço nas páginas
-- → page splits frequentes → fragmentação severa → impacto em I/O
-- Cenário de tuning: reconstruir índice com FILLFACTOR=80 e medir a diferença
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID('Producao.OrdemAbate') AND name = 'IX_OrdemAbate_Data')
    CREATE INDEX IX_OrdemAbate_Data ON Producao.OrdemAbate (data_abate) WITH (FILLFACTOR = 100);
GO

IF OBJECT_ID('Producao.LoteAnimal') IS NULL
CREATE TABLE Producao.LoteAnimal (
    id            INT          IDENTITY(1,1) NOT NULL,
    ordem_id      INT          NOT NULL,
    num_lote      VARCHAR(20)  NOT NULL,
    origem_estado VARCHAR(2)   NOT NULL,
    gta_numero    VARCHAR(20)  NOT NULL,
    qtd_animais   SMALLINT     NOT NULL,
    peso_total_kg DECIMAL(10,2) NOT NULL,
    CONSTRAINT PK_LoteAnimal PRIMARY KEY CLUSTERED (id),
    CONSTRAINT FK_LoteAnimal_Ordem FOREIGN KEY (ordem_id) REFERENCES Producao.OrdemAbate(id)
);
GO

IF OBJECT_ID('Producao.AnimalAbatido') IS NULL
CREATE TABLE Producao.AnimalAbatido (
    id              INT           IDENTITY(1,1) NOT NULL,
    lote_id         INT           NOT NULL,
    brinco_sisbov   CHAR(15)      NOT NULL,
    peso_entrada_kg DECIMAL(8,2)  NOT NULL,
    peso_carcaca_kg DECIMAL(8,2)  NOT NULL,
    -- rendimento_pct: coluna computada — cenário de internals (computed column + index)
    rendimento_pct  AS (CAST(peso_carcaca_kg / peso_entrada_kg * 100 AS DECIMAL(5,2))),
    status_sif      TINYINT       NOT NULL DEFAULT 1,  -- 1=aprovado, 2=condenado, 3=parcial
    cod_carcaca     CHAR(10)      NOT NULL,
    dt_abate        DATE          NOT NULL,
    turno_id        INT           NOT NULL,
    CONSTRAINT PK_AnimalAbatido PRIMARY KEY CLUSTERED (id),
    CONSTRAINT FK_AnimalAbatido_Turno FOREIGN KEY (turno_id) REFERENCES Producao.TurnoProducao(id),
    CONSTRAINT CK_AnimalAbatido_peso_entrada CHECK (peso_entrada_kg > 0),
    CONSTRAINT CK_AnimalAbatido_peso_carcaca CHECK (peso_carcaca_kg > 0)
    -- PLANTADO: sem índice em dt_abate e status_sif → scan em 15M linhas
    -- PLANTADO: sem FK para LoteAnimal → orphan data scenario
);
GO

IF OBJECT_ID('Producao.Rendimento') IS NULL
CREATE TABLE Producao.Rendimento (
    id              INT           IDENTITY(1,1) NOT NULL,
    ordem_id        INT           NOT NULL,
    descricao_corte VARCHAR(60)   NOT NULL,
    peso_bruto_kg   DECIMAL(10,2) NOT NULL,
    peso_liquido_kg DECIMAL(10,2) NOT NULL,
    pct_rendimento  AS (CAST(peso_liquido_kg / peso_bruto_kg * 100 AS DECIMAL(5,2))),
    dt_registro     DATETIME2(0)  NOT NULL DEFAULT SYSDATETIME(),
    CONSTRAINT PK_Rendimento PRIMARY KEY CLUSTERED (id),
    CONSTRAINT FK_Rendimento_Ordem FOREIGN KEY (ordem_id) REFERENCES Producao.OrdemAbate(id),
    CONSTRAINT CK_Rendimento_peso_bruto   CHECK (peso_bruto_kg > 0),
    CONSTRAINT CK_Rendimento_peso_liquido CHECK (peso_liquido_kg > 0)
);
GO
PRINT 'Schema Producao OK';
GO
