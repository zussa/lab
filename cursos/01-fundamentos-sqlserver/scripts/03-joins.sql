/*
  Módulo 3 – JOINs
  Banco: WideWorldImporters
*/
USE [WideWorldImporters];
GO

-- ── Bloco 3.1: INNER JOIN básico ──────────────────────────────────────────
-- Pedidos com nome do cliente
SELECT TOP 20
    o.OrderID,
    o.OrderDate,
    c.CustomerName,
    c.CreditLimit
FROM Sales.Orders    o
JOIN Sales.Customers c ON c.CustomerID = o.CustomerID
ORDER BY o.OrderDate DESC;


-- ── Bloco 3.2: Múltiplos JOINs ────────────────────────────────────────────
-- Linhas de pedido com produto, cliente e vendedor
SELECT TOP 30
    o.OrderID,
    o.OrderDate,
    c.CustomerName                      AS [Cliente],
    p.FullName                          AS [Vendedor],
    s.StockItemName                     AS [Produto],
    ol.Quantity,
    ol.UnitPrice,
    ol.Quantity * ol.UnitPrice          AS [Total Linha]
FROM Sales.OrderLines        ol
JOIN Sales.Orders            o  ON o.OrderID       = ol.OrderID
JOIN Sales.Customers         c  ON c.CustomerID    = o.CustomerID
JOIN Application.People      p  ON p.PersonID      = o.SalespersonPersonID
JOIN Warehouse.StockItems    s  ON s.StockItemID   = ol.StockItemID
ORDER BY o.OrderDate DESC, ol.OrderLineID;


-- ── Bloco 3.3: LEFT JOIN — encontrando gaps ───────────────────────────────
-- Clientes que nunca fizeram pedido
SELECT
    c.CustomerID,
    c.CustomerName,
    c.AccountOpenedDate
FROM Sales.Customers c
LEFT JOIN Sales.Orders o ON o.CustomerID = c.CustomerID
WHERE o.OrderID IS NULL
ORDER BY c.CustomerName;

-- Produtos nunca vendidos (sem aparição em InvoiceLines)
SELECT
    s.StockItemID,
    s.StockItemName,
    s.UnitPrice
FROM Warehouse.StockItems s
LEFT JOIN Sales.InvoiceLines il ON il.StockItemID = s.StockItemID
WHERE il.InvoiceLineID IS NULL
ORDER BY s.StockItemName;


-- ── Bloco 3.4: Agregação com JOIN ────────────────────────────────────────
-- Total de pedidos e valor médio por customer category
SELECT
    cc.CustomerCategoryName,
    COUNT(DISTINCT o.OrderID)           AS [Total Pedidos],
    COUNT(DISTINCT c.CustomerID)        AS [Total Clientes],
    CAST(AVG(
        ol.Quantity * ol.UnitPrice
    ) AS DECIMAL(10,2))                 AS [Ticket Médio por Linha]
FROM Sales.CustomerCategories cc
JOIN Sales.Customers          c  ON c.CustomerCategoryID  = cc.CustomerCategoryID
JOIN Sales.Orders             o  ON o.CustomerID          = c.CustomerID
JOIN Sales.OrderLines         ol ON ol.OrderID            = o.OrderID
GROUP BY cc.CustomerCategoryName
ORDER BY [Total Pedidos] DESC;


-- ── Bloco 3.5: Self JOIN ─────────────────────────────────────────────────
-- Funcionários com seus gestores (Application.People tem IsEmployee)
-- Note: WWI não tem FK explícita de hierarquia em People,
-- mas o padrão de self-join é útil para aprender
SELECT
    e.PersonID,
    e.FullName      AS [Funcionário],
    e.IsEmployee,
    e.IsSalesperson
FROM Application.People e
WHERE e.IsEmployee = 1
ORDER BY e.FullName;


-- ── EXERCÍCIOS ────────────────────────────────────────────────────────────
/*
  Ex 1: Liste todos os pedidos de 2016 com:
        OrderID, OrderDate, CustomerName, nome do vendedor (SalespersonPersonID)
        Ordene por CustomerName.

  Ex 2: Quais fornecedores (Purchasing.Suppliers) nunca tiveram uma
        PurchaseOrder? Use LEFT JOIN.

  Ex 3: Calcule o faturamento total por fornecedor (via produto vendido):
        Supplier → StockItem → InvoiceLine (Quantity * UnitPrice).
        Ordene pelo maior faturamento.

  Ex 4: Liste os top 10 vendedores (SalespersonPersonID) com mais pedidos,
        mostrando o nome completo do vendedor.
*/
