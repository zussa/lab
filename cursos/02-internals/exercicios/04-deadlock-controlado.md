# Exercício 4 — Deadlock Controlado

**Módulo:** 8 (Locking + Latching)
**Tempo estimado:** 60-90 minutos
**Pré-requisitos:** lab; leitura módulo 8; script 08-locking-latches.sql

---

## Contexto

Produzir um deadlock previsível, capturá-lo pelo xevent `system_health`, e fazer a análise estrutural — para que você consiga ler **qualquer** deadlock graph de produção depois.

## Objetivo

1. Provocar um deadlock entre 2 sessões
2. Localizar o XML do deadlock no system_health
3. Decompor: processos, recursos, owner mode, request mode, lock list
4. Propor mitigação estrutural (não cosmética)

---

## Passos

### Passo 1 — Setup (10min)

```sql
USE WideWorldImporters;
GO

DROP TABLE IF EXISTS dbo.ContaA;
DROP TABLE IF EXISTS dbo.ContaB;
GO

CREATE TABLE dbo.ContaA (Id INT PRIMARY KEY, Saldo MONEY);
CREATE TABLE dbo.ContaB (Id INT PRIMARY KEY, Saldo MONEY);

INSERT INTO dbo.ContaA VALUES (1, 1000);
INSERT INTO dbo.ContaB VALUES (1, 1000);
GO
```

### Passo 2 — Provocar deadlock (15min)

Abra **DUAS sessões** no SSMS conectadas a WideWorldImporters.

**Sessão A** (execute, pare):
```sql
BEGIN TRAN;
UPDATE dbo.ContaA SET Saldo = Saldo - 100 WHERE Id = 1;
-- Pause aqui! Não COMMIT.
```

**Sessão B** (execute, pare):
```sql
BEGIN TRAN;
UPDATE dbo.ContaB SET Saldo = Saldo - 50 WHERE Id = 1;
-- Pause aqui!
```

Agora:

**Sessão A** (execute):
```sql
UPDATE dbo.ContaB SET Saldo = Saldo + 100 WHERE Id = 1;
-- Vai ficar esperando (B segura ContaB com X)
```

**Sessão B** (execute):
```sql
UPDATE dbo.ContaA SET Saldo = Saldo + 50 WHERE Id = 1;
-- DEADLOCK detectado em ~5 segundos
```

Uma das sessões será morta com **erro 1205** (deadlock victim).

### Passo 3 — Localizar o deadlock graph (10min)

Rode o **bloco 8.7** do script 08. Encontre o evento mais recente.

Copie o XML do `Deadlock Graph` para um arquivo `meu-deadlock.xml`.

### Passo 4 — Decompor o XML (20min)

Localize no XML:

**processos** (`<process>`):
- ProcessID = ?
- isolationlevel = ?
- lasttranstarted = ?
- transactionname = ?
- inputbuf (qual era o SQL?)

Para cada processo, responda:
- O que ele tinha de lock? (`<owner>`)
- O que ele estava esperando? (`<waiter>`)
- Qual recurso é? (`<resource-list>` → tipo: keylock / pagelock / etc.)

### Passo 5 — Identificar o padrão (15min)

Após decompor, classifique o deadlock em UM destes padrões:

- [ ] **Convoy / acesso em ordens opostas:** A → B; B → A
- [ ] **Lock escalation:** UPDATE em massa escalou para object lock
- [ ] **Bookmark lookup:** acesso nonclustered + lookup ao clustered conflitando
- [ ] **Schema conflict:** ALTER TABLE durante DML
- [ ] Outro: ____

(Para este exercício, o padrão é claramente o primeiro — "convoy".)

### Passo 6 — Mitigação estrutural (15min)

Para o padrão identificado, escreva:

1. **Solução cosmética** (alivia sintoma): que poderia ser?
2. **Solução estrutural** (resolve o padrão): qual é? Por quê?
3. **Implementação concreta:** reescreva o procedimento exemplo abaixo para evitar o deadlock:

```sql
-- Original (vulnerável)
CREATE PROCEDURE dbo.Transferir
    @De INT, @Para INT, @Valor MONEY
AS
BEGIN
    BEGIN TRAN;
    UPDATE dbo.ContaA SET Saldo = Saldo - @Valor WHERE Id = @De;
    UPDATE dbo.ContaB SET Saldo = Saldo + @Valor WHERE Id = @Para;
    COMMIT;
END;
```

Versão segura (sua proposta):

```sql
-- (preencha aqui)
```

### Passo 7 — Cleanup

```sql
ROLLBACK;  -- nas sessões que sobreviveram

DROP TABLE dbo.ContaA;
DROP TABLE dbo.ContaB;
```

---

## Critérios de avaliação

- [ ] Conseguiu provocar deadlock no lab
- [ ] Localizou e leu o XML do system_health
- [ ] Identificou ordens de acesso conflitantes
- [ ] Propôs mitigação estrutural (ordem consistente de acesso)

## Anti-padrões

- ❌ "Solução: TRY/CATCH com retry" — alivia, não resolve
- ❌ "Solução: WITH (NOLOCK)" — não previne deadlock em writes (e gera outros problemas)
- ❌ Reduzir isolation level sem entender o impacto

---

## Submissão

Discord `#exercicio-04` com:
- XML do deadlock (anexo)
- Análise dos processos
- Proposta de versão segura da proc
