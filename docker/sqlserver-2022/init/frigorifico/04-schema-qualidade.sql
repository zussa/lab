-- 04-schema-qualidade.sql
USE FrigorificoABC;
GO
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'Qualidade')
    EXEC('CREATE SCHEMA Qualidade');
GO

IF OBJECT_ID('Qualidade.InspecaoSIF') IS NULL
CREATE TABLE Qualidade.InspecaoSIF (
    id                  INT           IDENTITY(1,1) NOT NULL,
    animal_id           INT           NOT NULL,  -- ref: Producao.AnimalAbatido
    inspetor_login      VARCHAR(50)   NOT NULL,
    dt_inspecao         DATETIME2(0)  NOT NULL,
    resultado           TINYINT       NOT NULL,  -- 1=aprovado, 2=condenado total, 3=condenado parcial
    motivo_condenacao   VARCHAR(100)  NULL,
    cod_condenacao      VARCHAR(10)   NULL,
    observacao          VARCHAR(500)  NULL,
    CONSTRAINT PK_InspecaoSIF PRIMARY KEY CLUSTERED (id)
    -- PLANTADO: sem FK para AnimalAbatido (referência cruzada — cenário de orphan data)
    -- PLANTADO: sem índice em animal_id → scan em 15M linhas para recall
);
GO

IF OBJECT_ID('Qualidade.LaudoLaboratorial') IS NULL
CREATE TABLE Qualidade.LaudoLaboratorial (
    id                  INT           IDENTITY(1,1) NOT NULL,
    lote_id             INT           NOT NULL,
    tipo_analise        VARCHAR(60)   NOT NULL,  -- microbiologico, quimico, fisico
    dt_coleta           DATE          NOT NULL,
    dt_resultado        DATE          NULL,
    resultado           VARCHAR(200)  NULL,
    aprovado            BIT           NOT NULL DEFAULT 1,
    laboratorio         VARCHAR(100)  NOT NULL,
    responsavel_tecnico VARCHAR(100)  NOT NULL,
    CONSTRAINT PK_LaudoLaboratorial PRIMARY KEY CLUSTERED (id),
    CONSTRAINT FK_Laudo_Lote FOREIGN KEY (lote_id) REFERENCES Producao.LoteAnimal(id)
);
GO

IF OBJECT_ID('Qualidade.CertificacaoLote') IS NULL
CREATE TABLE Qualidade.CertificacaoLote (
    id                 INT          IDENTITY(1,1) NOT NULL,
    lote_id            INT          NOT NULL,
    tipo               VARCHAR(12)  NOT NULL,  -- halal, kosher, organico, exportacao
    validade           DATE         NOT NULL,
    orgao_certificador VARCHAR(100) NOT NULL,
    numero_certificado VARCHAR(50)  NOT NULL,
    CONSTRAINT PK_CertificacaoLote PRIMARY KEY CLUSTERED (id),
    CONSTRAINT FK_Cert_Lote FOREIGN KEY (lote_id) REFERENCES Producao.LoteAnimal(id),
    CONSTRAINT CK_Cert_tipo CHECK (tipo IN ('halal','kosher','organico','exportacao'))
);
GO

IF OBJECT_ID('Qualidade.OcorrenciaSIF') IS NULL
CREATE TABLE Qualidade.OcorrenciaSIF (
    id               INT          IDENTITY(1,1) NOT NULL,
    turno_id         INT          NOT NULL,
    tipo             VARCHAR(60)  NOT NULL,
    descricao        VARCHAR(500) NOT NULL,
    acao_corretiva   VARCHAR(500) NULL,
    status           TINYINT      NOT NULL DEFAULT 1,  -- 1=aberta, 2=resolvida, 3=reincidente
    prazo_resolucao  DATE         NULL,
    CONSTRAINT PK_OcorrenciaSIF PRIMARY KEY CLUSTERED (id),
    CONSTRAINT FK_Ocorrencia_Turno FOREIGN KEY (turno_id) REFERENCES Producao.TurnoProducao(id)
);
GO

IF OBJECT_ID('Qualidade.RastreabilidadeLote') IS NULL
CREATE TABLE Qualidade.RastreabilidadeLote (
    id             INT          IDENTITY(1,1) NOT NULL,
    lote_origem_id INT          NOT NULL,
    produto_id     SMALLINT     NOT NULL,
    nf_id          INT          NULL,
    cliente_id     INT          NULL,
    dt_rastreio    DATETIME2(0) NOT NULL DEFAULT SYSDATETIME(),
    status_recall  TINYINT      NOT NULL DEFAULT 1,  -- 1=ok, 2=alerta, 3=recall
    CONSTRAINT PK_RastreabilidadeLote PRIMARY KEY CLUSTERED (id),
    CONSTRAINT FK_Rastr_Lote    FOREIGN KEY (lote_origem_id) REFERENCES Producao.LoteAnimal(id),
    CONSTRAINT FK_Rastr_Produto FOREIGN KEY (produto_id)     REFERENCES Estoque.ProdutoEstoque(id)
    -- PLANTADO: sem índice composto (lote_origem_id, produto_id) → query de recall lenta
);
GO
PRINT 'Schema Qualidade OK';
GO
