-- 05-seed-reference.sql
SET NOCOUNT ON;
USE FrigorificoABC;
GO

-- Linhas de produção
IF NOT EXISTS (SELECT 1 FROM Producao.LinhaProducao WHERE nome = 'Linha Bovinos A')
INSERT INTO Producao.LinhaProducao (nome, tipo, status) VALUES
    ('Linha Bovinos A',  'bovino', 1),
    ('Linha Bovinos B',  'bovino', 1),
    ('Linha Suínos',     'suino',  1);

-- Câmaras frias
IF NOT EXISTS (SELECT 1 FROM Estoque.CamaraFria WHERE nome = 'Câmara Resfriada 1')
INSERT INTO Estoque.CamaraFria (nome, tipo, capacidade_kg, temperatura_min, temperatura_max) VALUES
    ('Câmara Resfriada 1', 'resfriado', 500000, 0,  4),
    ('Câmara Resfriada 2', 'resfriado', 500000, 0,  4),
    ('Câmara Congelada 1', 'congelado', 800000, -25,-18),
    ('Câmara Congelada 2', 'congelado', 800000, -25,-18),
    ('Câmara Congelada 3', 'congelado', 600000, -25,-18);

-- Produtos (cortes bovinos)
IF NOT EXISTS (SELECT 1 FROM Estoque.ProdutoEstoque WHERE cod_produto = 'BOV-PICANHA')
INSERT INTO Estoque.ProdutoEstoque (cod_produto, descricao, categoria, unidade, peso_medio_kg, sif_registro) VALUES
    ('BOV-PICANHA',   'Picanha Bovina',           'Corte Nobre', 'KG', 1.200, 'SIF-001'),
    ('BOV-CONTRAFILE','Contrafilé Bovino',         'Corte Nobre', 'KG', 4.500, 'SIF-001'),
    ('BOV-ALCATRA',   'Alcatra Bovina',            'Corte Nobre', 'KG', 3.800, 'SIF-001'),
    ('BOV-COXAO-M',   'Coxão Mole Bovino',         'Traseiro',    'KG', 5.200, 'SIF-001'),
    ('BOV-COXAO-D',   'Coxão Duro Bovino',         'Traseiro',    'KG', 4.800, 'SIF-001'),
    ('BOV-PATINHO',   'Patinho Bovino',             'Traseiro',    'KG', 3.200, 'SIF-001'),
    ('BOV-LAGARTO',   'Lagarto Bovino',             'Traseiro',    'KG', 2.800, 'SIF-001'),
    ('BOV-FRALDINHA', 'Fraldinha Bovina',           'Dianteiro',   'KG', 1.500, 'SIF-001'),
    ('BOV-PALHETA',   'Paleta Bovina',              'Dianteiro',   'KG', 6.000, 'SIF-001'),
    ('BOV-ACEM',      'Acém Bovino',                'Dianteiro',   'KG', 5.500, 'SIF-001'),
    ('BOV-COSTELA',   'Costela Bovina',             'Costela',     'KG', 8.000, 'SIF-001'),
    ('BOV-MIOLO-AL',  'Miolo de Alcatra',           'Corte Nobre', 'KG', 1.800, 'SIF-001'),
    ('BOV-MAMINHA',   'Maminha Bovina',             'Traseiro',    'KG', 1.200, 'SIF-001'),
    ('BOV-BISTECA',   'Bisteca Bovina',             'Corte Nobre', 'KG', 0.350, 'SIF-001'),
    ('BOV-MOIDO-PTR', 'Carne Moída Patinho (PTR)',  'Processado',  'KG', 0.500, 'SIF-001'),
    ('SUC-MORCILLA',  'Morcilha Suína',             'Embutido',    'KG', 0.300, 'SIF-002'),
    ('SUC-LOMBO',     'Lombo Suíno',                'Corte Nobre', 'KG', 4.000, 'SIF-002'),
    ('BOV-MIUDO-FIG', 'Fígado Bovino',              'Miúdo',       'KG', 4.000, 'SIF-001'),
    ('BOV-MIUDO-COR', 'Coração Bovino',             'Miúdo',       'KG', 1.800, 'SIF-001'),
    ('BOV-SEBO',      'Sebo Bovino Industrial',     'Subproduto',  'KG', 1.000, NULL);

-- Clientes (5000 registros sintéticos)
IF NOT EXISTS (SELECT 1 FROM Vendas.Cliente WHERE cnpj = '00000013000101')
INSERT INTO Vendas.Cliente (razao_social, cnpj, segmento, uf, cidade, limite_credito, status)
SELECT
    'Cliente ' + CAST(n AS VARCHAR(4)) + ' ' + seg,
    RIGHT('00000000000000' + CAST(n * 13 + 1000000 AS VARCHAR(14)), 14),
    seg,
    uf,
    cidade,
    CAST((n % 10 + 1) * 50000 AS DECIMAL(14,2)),
    1
FROM (
    SELECT TOP 5000
        ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS n,
        CASE ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) % 4
            WHEN 0 THEN 'supermercado'
            WHEN 1 THEN 'atacado'
            WHEN 2 THEN 'exportacao'
            ELSE 'industria'
        END AS seg,
        CASE ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) % 5
            WHEN 0 THEN 'SP' WHEN 1 THEN 'MG' WHEN 2 THEN 'RS'
            WHEN 3 THEN 'PR' ELSE 'RJ'
        END AS uf,
        CASE ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) % 5
            WHEN 0 THEN 'São Paulo' WHEN 1 THEN 'Belo Horizonte'
            WHEN 2 THEN 'Porto Alegre' WHEN 3 THEN 'Curitiba' ELSE 'Rio de Janeiro'
        END AS cidade
    FROM sys.all_columns a CROSS JOIN sys.all_columns b
) x;

PRINT 'Dados de referência inseridos: linhas, câmaras, produtos, clientes';
GO
