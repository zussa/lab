-- 03-schema-vendas.sql
USE FrigorificoABC;
GO
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'Vendas')
    EXEC('CREATE SCHEMA Vendas');
GO

IF OBJECT_ID('Vendas.Cliente') IS NULL
CREATE TABLE Vendas.Cliente (
    id              INT          IDENTITY(1,1) NOT NULL,
    razao_social    VARCHAR(150) NOT NULL,
    cnpj            CHAR(14)     NOT NULL,
    segmento        VARCHAR(40)  NOT NULL,  -- supermercado, atacado, exportacao, industria
    uf              CHAR(2)      NOT NULL,
    cidade          VARCHAR(80)  NOT NULL,
    limite_credito  DECIMAL(14,2) NOT NULL DEFAULT 0,
    status          TINYINT      NOT NULL DEFAULT 1,  -- 1=ativo, 0=inativo
    CONSTRAINT PK_Cliente PRIMARY KEY CLUSTERED (id),
    CONSTRAINT UQ_Cliente_cnpj UNIQUE (cnpj)
);
GO

IF OBJECT_ID('Vendas.Pedido') IS NULL
CREATE TABLE Vendas.Pedido (
    id                   INT           IDENTITY(1,1) NOT NULL,
    cliente_id           INT           NOT NULL,
    dt_pedido            DATETIME2(0)  NOT NULL,
    dt_entrega_prevista  DATE          NOT NULL,
    status               TINYINT       NOT NULL DEFAULT 1,  -- 1=aberto, 2=confirmado, 3=entregue, 4=cancelado
    valor_total          DECIMAL(14,2) NOT NULL DEFAULT 0,
    vendedor_login       VARCHAR(50)   NOT NULL,
    cond_pagamento       VARCHAR(20)   NOT NULL,  -- 'à vista', '30 dias', '60 dias'
    CONSTRAINT PK_Pedido PRIMARY KEY CLUSTERED (id),
    CONSTRAINT FK_Pedido_Cliente FOREIGN KEY (cliente_id) REFERENCES Vendas.Cliente(id),
    CONSTRAINT CK_Pedido_status CHECK (status IN (1,2,3,4))
    -- PLANTADO: sem índice em cliente_id e dt_pedido → RLS + tuning scenario
);
GO

IF OBJECT_ID('Vendas.ItemPedido') IS NULL
CREATE TABLE Vendas.ItemPedido (
    id           INT           IDENTITY(1,1) NOT NULL,
    pedido_id    INT           NOT NULL,
    produto_id   SMALLINT      NOT NULL,
    qtd_kg       DECIMAL(10,2) NOT NULL,
    preco_unit   DECIMAL(10,4) NOT NULL,
    desconto_pct DECIMAL(5,2)  NOT NULL DEFAULT 0,
    valor_item   AS (CAST(qtd_kg * preco_unit * (1 - desconto_pct/100) AS DECIMAL(12,2))),
    CONSTRAINT PK_ItemPedido PRIMARY KEY CLUSTERED (id),
    CONSTRAINT FK_ItemPedido_Pedido  FOREIGN KEY (pedido_id)  REFERENCES Vendas.Pedido(id),
    CONSTRAINT FK_ItemPedido_Produto FOREIGN KEY (produto_id) REFERENCES Estoque.ProdutoEstoque(id)
);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID('Vendas.ItemPedido') AND name = 'IX_ItemPedido_Pedido')
    CREATE INDEX IX_ItemPedido_Pedido ON Vendas.ItemPedido (pedido_id);
GO

IF OBJECT_ID('Vendas.NotaFiscal') IS NULL
CREATE TABLE Vendas.NotaFiscal (
    id           INT          IDENTITY(1,1) NOT NULL,
    pedido_id    INT          NOT NULL,
    numero_nf    INT          NOT NULL,
    serie        CHAR(3)      NOT NULL DEFAULT '001',
    dt_emissao   DATETIME2(0) NOT NULL,
    valor_total  DECIMAL(14,2) NOT NULL,
    chave_acesso CHAR(44)     NOT NULL,
    status       TINYINT      NOT NULL DEFAULT 1,  -- 1=emitida, 2=cancelada, 3=denegada
    CONSTRAINT PK_NotaFiscal PRIMARY KEY CLUSTERED (id),
    CONSTRAINT FK_NotaFiscal_Pedido FOREIGN KEY (pedido_id) REFERENCES Vendas.Pedido(id),
    CONSTRAINT UQ_NotaFiscal_chave UNIQUE (chave_acesso)
);
GO

IF OBJECT_ID('Vendas.Expedicao') IS NULL
CREATE TABLE Vendas.Expedicao (
    id             INT          IDENTITY(1,1) NOT NULL,
    nf_id          INT          NOT NULL,
    placa_veiculo  CHAR(7)      NOT NULL,
    motorista_cpf  CHAR(11)     NOT NULL,  -- DDM target
    dt_saida       DATETIME2(0) NOT NULL,
    dt_entrega     DATETIME2(0) NULL,
    status         TINYINT      NOT NULL DEFAULT 1,  -- 1=em rota, 2=entregue, 3=devolvido
    CONSTRAINT PK_Expedicao PRIMARY KEY CLUSTERED (id),
    CONSTRAINT FK_Expedicao_NF FOREIGN KEY (nf_id) REFERENCES Vendas.NotaFiscal(id)
);
GO
PRINT 'Schema Vendas OK';
GO
