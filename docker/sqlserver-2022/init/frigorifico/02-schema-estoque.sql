-- 02-schema-estoque.sql
USE FrigorificoABC;
GO
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'Estoque')
    EXEC('CREATE SCHEMA Estoque');
GO

IF OBJECT_ID('Estoque.CamaraFria') IS NULL
CREATE TABLE Estoque.CamaraFria (
    id               TINYINT      IDENTITY(1,1) NOT NULL,
    nome             VARCHAR(60)  NOT NULL,
    tipo             VARCHAR(12)  NOT NULL,  -- resfriado, congelado
    capacidade_kg    DECIMAL(12,2) NOT NULL,
    temperatura_min  DECIMAL(5,2) NOT NULL,
    temperatura_max  DECIMAL(5,2) NOT NULL,
    CONSTRAINT PK_CamaraFria PRIMARY KEY CLUSTERED (id),
    CONSTRAINT CK_CamaraFria_tipo CHECK (tipo IN ('resfriado','congelado'))
);
GO

IF OBJECT_ID('Estoque.ProdutoEstoque') IS NULL
CREATE TABLE Estoque.ProdutoEstoque (
    id            SMALLINT     IDENTITY(1,1) NOT NULL,
    cod_produto   VARCHAR(20)  NOT NULL,
    descricao     VARCHAR(100) NOT NULL,
    categoria     VARCHAR(40)  NOT NULL,
    unidade       CHAR(2)      NOT NULL DEFAULT 'KG',
    peso_medio_kg DECIMAL(8,3) NOT NULL,
    sif_registro  VARCHAR(20)  NULL,
    CONSTRAINT PK_ProdutoEstoque PRIMARY KEY CLUSTERED (id),
    CONSTRAINT UQ_ProdutoEstoque_cod UNIQUE (cod_produto)
);
GO

IF OBJECT_ID('Estoque.MovimentacaoEstoque') IS NULL
CREATE TABLE Estoque.MovimentacaoEstoque (
    id              INT           IDENTITY(1,1) NOT NULL,
    produto_id      SMALLINT      NOT NULL,
    camara_id       TINYINT       NOT NULL,
    tipo            VARCHAR(14)   NOT NULL,  -- entrada, saida, transferencia, ajuste
    qtd_kg          DECIMAL(12,2) NOT NULL,
    lote_producao   VARCHAR(20)   NOT NULL,
    dt_movimento    DATETIME2(0)  NOT NULL,
    nf_referencia   VARCHAR(44)   NULL,
    operador_login  VARCHAR(50)   NOT NULL,
    CONSTRAINT PK_MovimentacaoEstoque PRIMARY KEY CLUSTERED (id),
    CONSTRAINT FK_MovEstoque_Produto FOREIGN KEY (produto_id) REFERENCES Estoque.ProdutoEstoque(id),
    CONSTRAINT FK_MovEstoque_Camara  FOREIGN KEY (camara_id)  REFERENCES Estoque.CamaraFria(id),
    CONSTRAINT CK_MovEstoque_tipo CHECK (tipo IN ('entrada','saida','transferencia','ajuste'))
    -- PLANTADO: sem índice em dt_movimento e produto_id → parameter sniffing severo
);
GO

IF OBJECT_ID('Estoque.SaldoEstoque') IS NULL
CREATE TABLE Estoque.SaldoEstoque (
    id          INT           IDENTITY(1,1) NOT NULL,
    produto_id  SMALLINT      NOT NULL,
    camara_id   TINYINT       NOT NULL,
    data_saldo  DATE          NOT NULL,
    qtd_kg      DECIMAL(14,2) NOT NULL,
    lote_producao VARCHAR(20) NOT NULL,
    CONSTRAINT PK_SaldoEstoque PRIMARY KEY CLUSTERED (id),
    CONSTRAINT UQ_SaldoEstoque UNIQUE (produto_id, camara_id, data_saldo, lote_producao),
    CONSTRAINT FK_SaldoEstoque_Produto FOREIGN KEY (produto_id) REFERENCES Estoque.ProdutoEstoque(id),
    CONSTRAINT FK_SaldoEstoque_Camara  FOREIGN KEY (camara_id)  REFERENCES Estoque.CamaraFria(id)
);
GO
PRINT 'Schema Estoque OK';
GO
