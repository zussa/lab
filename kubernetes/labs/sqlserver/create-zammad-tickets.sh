#!/usr/bin/env bash
# =============================================================================
# create-zammad-tickets.sh — FrigorificoABC
# Seeds 3 example support tickets in Zammad representing real SQL Server issues.
# =============================================================================
set -euo pipefail

ZAMMAD_BASE="${ZAMMAD_BASE:-http://zammad.h1-private-server}"
ZAMMAD_USER="${ZAMMAD_USER:-admin@example.com}"
ZAMMAD_PASSWORD="${ZAMMAD_PASSWORD:-admin}"
CUSTOMER_EMAIL="dba.frigorifico@frigorifico-abc.com.br"

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

_curl() {
  curl -s -u "${ZAMMAD_USER}:${ZAMMAD_PASSWORD}" \
    -H "Content-Type: application/json" \
    "$@"
}

ticket_exists() {
  local title="$1"
  local encoded
  encoded="$(python3 -c "import urllib.parse,sys; print(urllib.parse.quote(sys.argv[1]))" "${title}" 2>/dev/null \
             || printf '%s' "${title}" | sed 's/ /+/g')"
  local result
  result=$(_curl "${ZAMMAD_BASE}/api/v1/tickets/search?query=title%3A${encoded}&limit=1")
  local count
  if command -v jq &>/dev/null; then
    count=$(printf '%s' "${result}" | jq '.assets.Ticket | length // 0' 2>/dev/null || echo 0)
  else
    count=$(printf '%s' "${result}" | grep -c '"id"' || echo 0)
  fi
  [ "${count}" -gt 0 ]
}

create_ticket() {
  local title="$1"
  local priority_id="$2"  # 2=normal 3=high
  local body="$3"

  printf '\n>>> Creating ticket: %s\n' "${title}"

  if ticket_exists "${title}"; then
    echo "    SKIP — ticket with this title already exists."
    return
  fi

  # Create ticket + inline article in a single request
  local payload
  # Build payload: jq first (portable), @Q fallback requires bash 4.4+
  if command -v jq &>/dev/null; then
    payload=$(jq -n \
      --arg title   "${title}" \
      --argjson pri  "${priority_id}" \
      --arg body    "${body}" \
      --arg email   "${CUSTOMER_EMAIL}" \
      '{
        title: $title,
        group: "Users",
        priority_id: $pri,
        state: "new",
        customer: $email,
        article: {
          subject: $title,
          body: $body,
          type: "note",
          internal: false,
          sender: "Customer"
        }
      }')
  else
    # Requires bash 4.4+ for the @Q quoting operator
    payload=$(cat <<JSON
{
  "title": ${title@Q},
  "group": "Users",
  "priority_id": ${priority_id},
  "state": "new",
  "customer": "${CUSTOMER_EMAIL}",
  "article": {
    "subject": ${title@Q},
    "body": ${body@Q},
    "type": "note",
    "internal": false,
    "sender": "Customer"
  }
}
JSON
)
  fi

  local response
  response=$(_curl -X POST "${ZAMMAD_BASE}/api/v1/tickets" -d "${payload}")

  local ticket_id
  if command -v jq &>/dev/null; then
    ticket_id=$(printf '%s' "${response}" | jq -r '.id // empty')
  else
    ticket_id=$(printf '%s' "${response}" | grep -o '"id":[0-9]*' | head -1 | grep -o '[0-9]*')
  fi

  if [ -n "${ticket_id}" ]; then
    echo "    OK — ticket created with id=${ticket_id}"
  else
    echo "    ERROR — unexpected response:"
    printf '%s\n' "${response}" | head -20
    return 1
  fi
}

# ---------------------------------------------------------------------------
# Ensure customer user exists (create if not found)
# ---------------------------------------------------------------------------
ensure_customer() {
  printf '\n>>> Ensuring customer user exists: %s\n' "${CUSTOMER_EMAIL}"
  local result
  result=$(_curl "${ZAMMAD_BASE}/api/v1/users/search?query=${CUSTOMER_EMAIL}&limit=1")
  local found=0
  if command -v jq &>/dev/null; then
    found=$(printf '%s' "${result}" | jq 'length // 0')
  else
    found=$(printf '%s' "${result}" | grep -c '"id"' || echo 0)
  fi

  if [ "${found}" -gt 0 ]; then
    echo "    Customer already exists — skipping creation."
    return
  fi

  local payload
  if command -v jq &>/dev/null; then
    payload=$(jq -n \
      --arg email "${CUSTOMER_EMAIL}" \
      '{
        firstname: "DBA",
        lastname: "FrigorificoABC",
        email: $email,
        roles: ["Customer"]
      }')
  else
    payload="{\"firstname\":\"DBA\",\"lastname\":\"FrigorificoABC\",\"email\":\"${CUSTOMER_EMAIL}\",\"roles\":[\"Customer\"]}"
  fi

  local response
  response=$(_curl -X POST "${ZAMMAD_BASE}/api/v1/users" -d "${payload}")
  if command -v jq &>/dev/null; then
    local uid
    uid=$(printf '%s' "${response}" | jq -r '.id // empty')
    [ -n "${uid}" ] && echo "    Customer created with id=${uid}" || { echo "    ERROR creating customer:"; printf '%s\n' "${response}" | head -10; }
  else
    echo "    Customer creation attempted."
  fi
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

echo "============================================================"
echo " Zammad Ticket Seed — FrigorificoABC SQL Server Lab"
echo "============================================================"
echo " Zammad  : ${ZAMMAD_BASE}"
echo " Auth    : ${ZAMMAD_USER}"
echo ""

# Verify connectivity
if ! _curl "${ZAMMAD_BASE}/api/v1/users/me" | grep -q '"id"'; then
  echo "ERROR: Cannot reach Zammad at ${ZAMMAD_BASE} or authentication failed."
  echo "       Set ZAMMAD_USER and ZAMMAD_PASSWORD and try again."
  exit 1
fi
echo "    Connectivity OK."

ensure_customer

# ---------------------------------------------------------------------------
# Ticket 1 — Rastreabilidade / recall / SIF audit
# ---------------------------------------------------------------------------
create_ticket \
  "Lentidão crítica na consulta de rastreabilidade de recall — impacto na auditoria SIF" \
  3 \
  "Boa tarde. Estamos com uma situação crítica: a consulta de rastreabilidade utilizada nas auditorias do SIF está demorando mais de 30 segundos para retornar resultados. A auditoria ocorre amanhã às 9h. Precisamos urgentemente de suporte para identificar e resolver o gargalo de performance no banco FrigorificoABC. A query em questão envolve as tabelas Qualidade.RastreabilidadeLote, Producao.LoteAnimal e Vendas.NotaFiscal."

# ---------------------------------------------------------------------------
# Ticket 2 — Deadlock na expedição
# ---------------------------------------------------------------------------
create_ticket \
  "Deadlock recorrente na linha de expedição às 14h — impacto no faturamento" \
  3 \
  "Identificamos um padrão de deadlock que ocorre diariamente entre 13h30 e 14h30, coincidindo com o pico de expedição. O erro é: 'Transaction (Process ID XX) was deadlocked on lock resources with another process and has been chosen as the deadlock victim.' As tabelas envolvidas parecem ser Vendas.Expedicao e Estoque.MovimentacaoEstoque. Isso está impedindo o faturamento e causando retrabalho para os operadores."

# ---------------------------------------------------------------------------
# Ticket 3 — Relatório mensal lento
# ---------------------------------------------------------------------------
create_ticket \
  "Relatório mensal de produção demorando 4 minutos — diretoria cobrando SLA" \
  2 \
  "O relatório de fechamento mensal que consolida dados de Producao.AnimalAbatido, Producao.Rendimento e Estoque.SaldoEstoque está demorando em média 4 minutos para executar. No mês passado era de 45 segundos. A diretoria definiu SLA de 2 minutos. Já verificamos que nenhum índice foi reconstruído recentemente. Podem analisar?"

echo ""
echo "============================================================"
echo " Seed complete."
echo "============================================================"
