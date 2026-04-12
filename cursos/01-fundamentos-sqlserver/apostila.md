# Apostila – Fundamentos do SQL Server
### Curso 01 | Banco: WideWorldImporters

---

## Capítulo 1 – Explorando o Ambiente

### 1.1 Conectando ao SQL Server

O SQL Server escuta na porta **1433** por padrão.
No lab Docker, a string de conexão é:

```
Server: localhost,1433
User:   sa
Password: (definida no .env)
Database: WideWorldImporters
```

### 1.2 Bancos de sistema

```sql
SELECT name, state_desc, recovery_model_desc
FROM sys.databases;
```

| Database | Papel |
|---|---|
| `master` | Logins, configurações de instância |
| `model` | Template para novos bancos |
| `msdb` | Jobs, alertas, histórico de backup |
| `tempdb` | Temporárias, work tables, version store |

### 1.3 Catálogo de objetos

```sql
USE WideWorldImporters;

-- Listar tabelas e suas linhas aproximadas
SELECT
    s.name  AS [Schema],
    t.name  AS [Tabela],
    p.rows  AS [Linhas Aprox]
FROM sys.tables       t
JOIN sys.schemas      s ON s.schema_id = t.schema_id
JOIN sys.partitions   p ON p.object_id = t.object_id AND p.index_id <= 1
ORDER BY s.name, t.name;
```

### 1.4 Tipos de dados essenciais

| Tipo | Uso típico | Observação |
|---|---|---|
| `INT` / `BIGINT` | IDs, contadores | Prefira `INT` quando possível |
| `NVARCHAR(n)` | Strings Unicode | Prefira `NVARCHAR` a `VARCHAR` para nomes |
| `DATE` / `DATETIME2` | Datas | `DATETIME2` tem mais precisão que `DATETIME` |
| `DECIMAL(p,s)` | Valores monetários | Nunca use `FLOAT` para dinheiro |
| `BIT` | Booleanos | 0 = false, 1 = true |

---

## Capítulo 2 – SELECT Básico

### 2.1 Anatomia de um SELECT

```sql
SELECT  <colunas>
FROM    <tabela>
WHERE   <filtro>
ORDER BY <ordem>;
```

A ordem de execução lógica (≠ ordem de escrita):
**FROM → WHERE → SELECT → ORDER BY**

### 2.2 Filtrando com WHERE

```sql
-- Clientes da cidade de New York
SELECT CustomerName, DeliveryAddressLine1
FROM Sales.Customers
WHERE DeliveryCityID = (
    SELECT CityID FROM Application.Cities WHERE CityName = 'New York'
);
```

Operadores de comparação: `=`, `<>`, `>`, `<`, `>=`, `<=`

```sql
-- Pedidos de outubro de 2015
SELECT OrderID, CustomerID, OrderDate
FROM Sales.Orders
WHERE OrderDate BETWEEN '2015-10-01' AND '2015-10-31';

-- Itens com descrição contendo "USB"
SELECT StockItemName, UnitPrice
FROM Warehouse.StockItems
WHERE StockItemName LIKE '%USB%';

-- Clientes em lista de cidades
SELECT CustomerName
FROM Sales.Customers
WHERE DeliveryCityID IN (SELECT CityID FROM Application.Cities
                         WHERE StateProvinceID = 43);  -- New York State
```

### 2.3 NULL

NULL não é zero nem string vazia — é ausência de valor.

```sql
-- Pedidos sem comentário (campo nulo)
SELECT OrderID, Comments
FROM Sales.Orders
WHERE Comments IS NULL;        -- CORRETO
-- WHERE Comments = NULL       -- ERRADO — sempre retorna 0 linhas
```

### 2.4 TOP e OFFSET-FETCH

```sql
-- Os 10 produtos mais caros
SELECT TOP 10 StockItemName, UnitPrice
FROM Warehouse.StockItems
ORDER BY UnitPrice DESC;

-- Paginação: página 3, 10 itens por página
SELECT StockItemName, UnitPrice
FROM Warehouse.StockItems
ORDER BY UnitPrice DESC
OFFSET 20 ROWS FETCH NEXT 10 ROWS ONLY;
```

### Exercícios – Capítulo 2

1. Liste todos os clientes cujo `CustomerName` começa com "Wingtip".
2. Quais pedidos foram feitos em 2016 com mais de 5 linhas? (use `Sales.OrderLines`)
3. Encontre todos os `StockItems` com `QuantityPerOuter` maior que 20 e preço acima de $10.

---

## Capítulo 3 – JOINs

### 3.1 Tipos de JOIN

```
Tabela A ──── JOIN ──── Tabela B
```

| Tipo | Retorna |
|---|---|
| `INNER JOIN` | Apenas linhas que têm correspondência em ambas |
| `LEFT JOIN` | Todas de A + correspondências de B (NULL quando não há) |
| `RIGHT JOIN` | Todas de B + correspondências de A |
| `FULL OUTER JOIN` | Todas de ambas |
| `CROSS JOIN` | Produto cartesiano (n × m linhas) |

### 3.2 INNER JOIN

```sql
-- Pedidos com nome do cliente
SELECT
    o.OrderID,
    o.OrderDate,
    c.CustomerName
FROM Sales.Orders    o
JOIN Sales.Customers c ON c.CustomerID = o.CustomerID
ORDER BY o.OrderDate DESC;
```

### 3.3 LEFT JOIN — identificando gaps

```sql
-- Clientes que NUNCA fizeram pedido
SELECT c.CustomerID, c.CustomerName
FROM Sales.Customers c
LEFT JOIN Sales.Orders o ON o.CustomerID = c.CustomerID
WHERE o.OrderID IS NULL;
```

### 3.4 Múltiplos JOINs

```sql
-- Linhas de pedido com dados do produto e do cliente
SELECT
    o.OrderID,
    c.CustomerName,
    s.StockItemName,
    ol.Quantity,
    ol.UnitPrice,
    ol.Quantity * ol.UnitPrice AS Total
FROM Sales.OrderLines    ol
JOIN Sales.Orders        o  ON o.OrderID       = ol.OrderID
JOIN Sales.Customers     c  ON c.CustomerID    = o.CustomerID
JOIN Warehouse.StockItems s  ON s.StockItemID  = ol.StockItemID
ORDER BY o.OrderID, ol.OrderLineID;
```

### Exercícios – Capítulo 3

1. Liste todos os pedidos de 2016 com o nome do cliente e do vendedor (`Application.People`).
2. Quais produtos nunca foram vendidos? (use LEFT JOIN com `Sales.InvoiceLines`)
3. Mostre cada fornecedor (`Purchasing.Suppliers`) com o total de ordens de compra.

---

## Capítulo 4 – Agregações e GROUP BY

### 4.1 Funções de agregação

| Função | Resultado |
|---|---|
| `COUNT(*)` | Conta todas as linhas |
| `COUNT(coluna)` | Conta linhas não-NULL |
| `SUM(coluna)` | Soma |
| `AVG(coluna)` | Média |
| `MIN` / `MAX` | Mínimo / máximo |

### 4.2 GROUP BY

```sql
-- Quantidade de pedidos por cliente
SELECT
    c.CustomerName,
    COUNT(o.OrderID)         AS [Total Pedidos],
    MIN(o.OrderDate)         AS [Primeiro Pedido],
    MAX(o.OrderDate)         AS [Último Pedido]
FROM Sales.Customers c
JOIN Sales.Orders    o ON o.CustomerID = c.CustomerID
GROUP BY c.CustomerName
ORDER BY [Total Pedidos] DESC;
```

**Regra:** toda coluna no SELECT que não está em uma função de agregação
**deve** aparecer no GROUP BY.

### 4.3 HAVING — filtrando grupos

```sql
-- Clientes com mais de 50 pedidos
SELECT
    c.CustomerName,
    COUNT(o.OrderID) AS [Total Pedidos]
FROM Sales.Customers c
JOIN Sales.Orders    o ON o.CustomerID = c.CustomerID
GROUP BY c.CustomerName
HAVING COUNT(o.OrderID) > 50
ORDER BY [Total Pedidos] DESC;
```

`WHERE` filtra linhas antes do GROUP BY.
`HAVING` filtra grupos depois do GROUP BY.

### 4.4 ROLLUP e CUBE

```sql
-- Total por cliente e grand total (ROLLUP)
SELECT
    c.CustomerName,
    YEAR(o.OrderDate)  AS Ano,
    COUNT(*)           AS Pedidos
FROM Sales.Orders    o
JOIN Sales.Customers c ON c.CustomerID = o.CustomerID
GROUP BY ROLLUP(c.CustomerName, YEAR(o.OrderDate));
```

### Exercícios – Capítulo 4

1. Qual o faturamento total por mês/ano? (use `Sales.InvoiceLines`)
2. Quais os 5 produtos mais vendidos em quantidade?
3. Qual o ticket médio por customer category?

---

## Capítulo 5 – Subqueries e CTEs

### 5.1 Subquery no WHERE

```sql
-- Pedidos acima da média de linhas por pedido
SELECT OrderID, COUNT(*) AS Linhas
FROM Sales.OrderLines
GROUP BY OrderID
HAVING COUNT(*) > (
    SELECT AVG(LinhasPorPedido)
    FROM (
        SELECT OrderID, COUNT(*) AS LinhasPorPedido
        FROM Sales.OrderLines
        GROUP BY OrderID
    ) sub
);
```

### 5.2 CTE (Common Table Expression)

A mesma query com CTE — mais legível:

```sql
WITH LinhasPorPedido AS (
    SELECT OrderID, COUNT(*) AS Linhas
    FROM Sales.OrderLines
    GROUP BY OrderID
),
MediaLinhas AS (
    SELECT AVG(CAST(Linhas AS FLOAT)) AS Media
    FROM LinhasPorPedido
)
SELECT l.OrderID, l.Linhas
FROM LinhasPorPedido l
CROSS JOIN MediaLinhas m
WHERE l.Linhas > m.Media
ORDER BY l.Linhas DESC;
```

### 5.3 CTE Recursiva — hierarquias

```sql
-- Hierarquia de funcionários (Application.People não tem hierarquia,
-- exemplo didático com estrutura recursiva)
WITH Hierarquia AS (
    -- Âncora: nível 0
    SELECT PersonID, FullName, 0 AS Nivel
    FROM Application.People
    WHERE IsEmployee = 1 AND PersonID = 3   -- ponto de partida

    UNION ALL

    -- Recursão
    SELECT p.PersonID, p.FullName, h.Nivel + 1
    FROM Application.People p
    JOIN Hierarquia          h ON h.PersonID = p.PersonID  -- adaptar para FK real
)
SELECT * FROM Hierarquia;
```

### Exercícios – Capítulo 5

1. Liste os clientes cujo total de pedidos está acima da média geral.
2. Reescreva a query de top-5 produtos mais vendidos usando CTE.
3. Encontre pedidos cujo valor total seja maior que a média de pedidos do mesmo cliente.

---

## Capítulo 6 – DML: INSERT, UPDATE, DELETE

### 6.1 INSERT

```sql
-- Criamos uma tabela de lab para não alterar os dados originais
CREATE TABLE Sales.Lab_Pedidos_Teste (
    PedidoID    INT IDENTITY(1,1) PRIMARY KEY,
    ClienteNome NVARCHAR(100) NOT NULL,
    DataPedido  DATE          NOT NULL DEFAULT GETDATE(),
    Observacao  NVARCHAR(500)
);

-- INSERT simples
INSERT INTO Sales.Lab_Pedidos_Teste (ClienteNome, Observacao)
VALUES ('Cliente Lab', 'Teste de INSERT');

-- INSERT a partir de SELECT
INSERT INTO Sales.Lab_Pedidos_Teste (ClienteNome, DataPedido)
SELECT TOP 5 CustomerName, GETDATE()
FROM Sales.Customers
ORDER BY CustomerID;
```

### 6.2 UPDATE

```sql
-- Atualiza com critério
UPDATE Sales.Lab_Pedidos_Teste
SET Observacao = 'Atualizado em ' + CONVERT(NVARCHAR, GETDATE(), 103)
WHERE ClienteNome LIKE '%Lab%';

-- UPDATE com JOIN (padrão T-SQL)
UPDATE lp
SET lp.Observacao = 'Cliente: ' + c.CustomerName
FROM Sales.Lab_Pedidos_Teste lp
JOIN Sales.Customers         c ON c.CustomerName = lp.ClienteNome;
```

### 6.3 DELETE e TRUNCATE

```sql
-- DELETE com critério
DELETE FROM Sales.Lab_Pedidos_Teste
WHERE DataPedido < '2020-01-01';

-- TRUNCATE — remove tudo, mais rápido, não é logado linha a linha
TRUNCATE TABLE Sales.Lab_Pedidos_Teste;

-- Cleanup
DROP TABLE IF EXISTS Sales.Lab_Pedidos_Teste;
```

**TRUNCATE vs DELETE:**
| | DELETE | TRUNCATE |
|---|---|---|
| Filtro WHERE | Sim | Não |
| Log de transação | Por linha | Por página/extent |
| Reseta IDENTITY | Não | Sim |
| Rollback possível | Sim | Sim (se em transação) |

---

## Capítulo 7 – DDL e Constraints

### 7.1 CREATE TABLE

```sql
CREATE TABLE Warehouse.Lab_Produtos (
    ProdutoID    INT           IDENTITY(1,1),
    SKU          NVARCHAR(20)  NOT NULL,
    Nome         NVARCHAR(100) NOT NULL,
    Preco        DECIMAL(10,2) NOT NULL CHECK (Preco > 0),
    Estoque      INT           NOT NULL DEFAULT 0,
    Ativo        BIT           NOT NULL DEFAULT 1,
    CriadoEm    DATETIME2     NOT NULL DEFAULT SYSDATETIME(),
    -- Constraints nomeadas (boas práticas)
    CONSTRAINT PK_Lab_Produtos      PRIMARY KEY (ProdutoID),
    CONSTRAINT UQ_Lab_Produtos_SKU  UNIQUE      (SKU)
);
```

### 7.2 Índices

```sql
-- Índice não-clusterizado para buscas por nome
CREATE NONCLUSTERED INDEX IX_Lab_Produtos_Nome
    ON Warehouse.Lab_Produtos (Nome ASC)
    INCLUDE (Preco, Estoque);

-- Ver índices de uma tabela
SELECT i.name, i.type_desc, ic.key_ordinal, c.name AS coluna
FROM sys.indexes          i
JOIN sys.index_columns    ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id
JOIN sys.columns          c  ON c.object_id  = i.object_id AND c.column_id = ic.column_id
WHERE i.object_id = OBJECT_ID('Warehouse.Lab_Produtos')
ORDER BY i.index_id, ic.key_ordinal;
```

### 7.3 Limpeza

```sql
DROP TABLE IF EXISTS Warehouse.Lab_Produtos;
```

---

## Resumo das Boas Práticas

- Use **aliases** (`o`, `c`, `s`) para legibilidade em queries com JOIN
- Prefira **NVARCHAR** para strings e **DECIMAL** para valores monetários
- Nunca use `SELECT *` em produção — especifique colunas
- Teste DELETEs e UPDATEs com SELECT primeiro (mesmo WHERE clause)
- Use **transações explícitas** (`BEGIN TRAN / COMMIT / ROLLBACK`) em DML crítico
- Nomeie constraints (`PK_`, `UQ_`, `FK_`, `CK_`, `IX_`)
- Evite `NOLOCK` (`WITH (NOLOCK)`) — causa leitura suja; prefira snapshot isolation
